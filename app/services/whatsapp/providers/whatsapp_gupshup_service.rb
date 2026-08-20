class Whatsapp::Providers::WhatsappGupshupService < Whatsapp::Providers::BaseService
  def send_message(phone_number, message)
    @message = message

    if message.attachments.present?
      send_attachment_message(phone_number, message)
    elsif message.content_type == 'input_select'
      send_interactive_text_message(phone_number, message)
    else
      send_text_message(phone_number, message)
    end
  end

  def send_template(phone_number, template_info, message)
    template_body = template_body_parameters(template_info)

    request_body = {
      messaging_product: 'whatsapp',
      recipient_type: 'individual',
      to: phone_number,
      type: 'template',
      template: template_body
    }

    response = HTTParty.post(
      message_endpoint,
      headers: api_headers,
      body: request_body.to_json
    )

    process_response(response, message)
  end

  def sync_templates
    whatsapp_channel.mark_message_templates_updated
    templates = fetch_gupshup_templates
    whatsapp_channel.update(message_templates: templates, message_templates_last_updated: Time.now.utc) if templates.present?
  end

  def create_template(template_params)
    result = gupshup_client.create_template(whatsapp_channel.provider_config['app_id'], normalize_template_params(template_params))
    sync_templates
    result
  end

  def update_template(template_id, template_params)
    result = gupshup_client.update_template(whatsapp_channel.provider_config['app_id'], template_id, normalize_template_params(template_params))
    sync_templates
    result
  end

  def delete_template(element_name, template_id)
    result = gupshup_client.delete_template(whatsapp_channel.provider_config['app_id'], element_name, template_id)
    sync_templates
    result
  end

  def validate_provider_config?
    response = Whatsapp::GupshupPartnerApiClient.new(whatsapp_channel.provider_config['api_key'])
                                        .validate_app?(whatsapp_channel.provider_config['app_id'])
    response
  end

  def api_headers
    { 'Authorization' => whatsapp_channel.provider_config['api_key'], 'Content-Type' => 'application/json' }
  end

  def media_url(media_id, _phone_number_id = nil)
    "#{api_base_path}/partner/app/#{whatsapp_channel.provider_config['app_id']}/media/#{media_id}"
  end

  def error_message(response)
    parsed_response = response.parsed_response
    return response.body unless parsed_response.is_a?(Hash)

    error = parsed_response['error']
    return error['message'] if error.is_a?(Hash)
    return error if error.present?

    parsed_response['message'] || response.body
  end

  private

  def api_base_path
    ENV.fetch('GUPSHUP_API_BASE_URL', 'https://partner.gupshup.io')
  end

  def message_endpoint
    "#{api_base_path}/partner/app/#{whatsapp_channel.provider_config['app_id']}/v3/message"
  end

  def send_text_message(phone_number, message)
    response = HTTParty.post(
      message_endpoint,
      headers: api_headers,
      body: {
        messaging_product: 'whatsapp',
        context: whatsapp_reply_context(message),
        to: phone_number,
        text: { body: message.outgoing_content },
        type: 'text'
      }.to_json
    )

    process_response(response, message)
  end

  def send_attachment_message(phone_number, message)
    attachment = message.attachments.first
    url = attachment_download_url(attachment, message)
    return if url.blank?

    type = %w[image audio video].include?(attachment.file_type) ? attachment.file_type : 'document'
    type_content = { 'link' => url }
    type_content['caption'] = message.outgoing_content unless %w[audio sticker].include?(type)
    type_content['filename'] = attachment.file.filename.to_s if type == 'document'

    response = HTTParty.post(
      message_endpoint,
      headers: api_headers,
      body: {
        messaging_product: 'whatsapp',
        context: whatsapp_reply_context(message),
        to: phone_number,
        type: type,
        type.to_s => type_content
      }.to_json
    )

    process_response(response, message)
  end

  def send_interactive_text_message(phone_number, message)
    payload = create_payload_based_on_items(message)

    response = HTTParty.post(
      message_endpoint,
      headers: api_headers,
      body: {
        messaging_product: 'whatsapp',
        to: phone_number,
        interactive: payload,
        type: 'interactive'
      }.to_json
    )

    process_response(response, message)
  end

  def whatsapp_reply_context(message)
    reply_to = message.content_attributes[:in_reply_to_external_id]
    return nil if reply_to.blank?

    { message_id: reply_to }
  end

  def template_body_parameters(template_info)
    template_body = {
      name: template_info[:name],
      language: {
        policy: 'deterministic',
        code: template_info[:lang_code]
      }
    }

    template_body[:components] = template_info[:parameters] || []
    template_body
  end

  def fetch_gupshup_templates
    gupshup_client.fetch_templates(whatsapp_channel.provider_config['app_id'])
  end

  def gupshup_client
    @gupshup_client ||= Whatsapp::GupshupPartnerApiClient.new(whatsapp_channel.provider_config['api_key'])
  end

  def normalize_template_params(template_params)
    params = template_params.to_h.symbolize_keys
    category = normalize_template_category(params[:category])

    params[:category] = category
    params[:templateType] = normalize_template_type(params[:templateType])
    params[:vertical] = params[:vertical].presence || ENV.fetch('GUPSHUP_TEMPLATE_VERTICAL', 'TEXT')
    params[:languageCode] = params[:languageCode].presence || 'es'
    params[:allowTemplateCategoryChange] = false if params[:allowTemplateCategoryChange].nil?
    params[:example] = generate_template_example(params[:content]) if params[:example].blank? && params[:content].present?
    params[:enableSample] = params[:example].present? if params[:enableSample].nil?

    compact_form_params(params)
  end

  def normalize_template_category(category)
    normalized_category = category.to_s.upcase
    return normalized_category if %w[AUTHENTICATION MARKETING UTILITY].include?(normalized_category)

    'UTILITY'
  end

  def normalize_template_type(template_type)
    normalized_type = template_type.to_s.upcase
    supported_types = %w[TEXT IMAGE LOCATION PRODUCT CATALOG LTO CAROUSEL VIDEO DOCUMENT]
    return normalized_type if supported_types.include?(normalized_type)

    'TEXT'
  end

  def generate_template_example(content)
    content.to_s.gsub(/\{\{[^}]+\}\}/, 'ejemplo')
  end

  def compact_form_params(params)
    params.each_with_object({}) do |(key, value), result|
      next if value.nil? || (value.respond_to?(:empty?) && value.empty?)

      result[key] = value.is_a?(Array) || value.is_a?(Hash) ? value.to_json : value
    end
  end
end
