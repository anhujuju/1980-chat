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
    result = gupshup_client.create_template(whatsapp_channel.provider_config['app_id'], template_params)
    sync_templates
    result
  end

  def update_template(template_id, template_params)
    result = gupshup_client.update_template(whatsapp_channel.provider_config['app_id'], template_id, template_params)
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
    "#{api_base_path}/v3/media/#{media_id}"
  end

  def error_message(response)
    response.parsed_response&.dig('error', 'message')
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
    type = %w[image audio video].include?(attachment.file_type) ? attachment.file_type : 'document'
    type_content = { 'link' => attachment.download_url }
    type_content['caption'] = message.outgoing_content unless %w[audio sticker].include?(type)
    type_content['filename'] = attachment.file.filename if type == 'document'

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
end