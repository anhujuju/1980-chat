class Whatsapp::Providers::WhatsappCloudService < Whatsapp::Providers::BaseService
  TEMPLATE_FIELDS = Whatsapp::MetaTemplateApiClient::TEMPLATE_FIELDS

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
      recipient_type: 'individual', # Only individual messages supported (not group messages)
      to: phone_number,
      type: 'template',
      template: template_body
    }

    response = HTTParty.post(
      "#{phone_id_path}/messages",
      headers: api_headers,
      body: request_body.to_json
    )

    process_response(response, message)
  end

  def sync_templates
    whatsapp_channel.mark_message_templates_updated
    templates = meta_template_client.fetch_templates
    whatsapp_channel.update!(message_templates: templates, message_templates_last_updated: Time.current.utc)
  end

  def create_template(template_params)
    result = meta_template_client.create(template_params)
    refresh_templates_after_mutation
    result
  end

  def update_template(template_id, template_params)
    result = meta_template_client.update(template_id, template_params)
    refresh_templates_after_mutation
    result
  end

  def delete_template(element_name, template_id = nil)
    result = meta_template_client.delete(element_name, template_id)
    refresh_templates_after_mutation
    result
  end

  def validate_provider_config?
    meta_template_client.valid_credentials?
  end

  def api_headers
    { 'Authorization' => "Bearer #{whatsapp_channel.provider_config['api_key']}", 'Content-Type' => 'application/json' }
  end

  def media_url(media_id, phone_number_id = nil)
    url = "#{api_base_path}/#{api_version}/#{media_id}"
    url += "?phone_number_id=#{phone_number_id}" if phone_number_id
    url
  end

  def api_base_path
    ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')
  end

  def api_version
    ENV.fetch('WHATSAPP_CLOUD_API_VERSION', 'v24.0')
  end

  # TODO: See if we can unify the API versions and for both paths and make it consistent with out facebook app API versions
  def phone_id_path
    "#{api_base_path}/#{api_version}/#{whatsapp_channel.provider_config['phone_number_id']}"
  end

  def business_account_path
    "#{api_base_path}/#{api_version}/#{whatsapp_channel.provider_config['business_account_id']}"
  end

  def send_text_message(phone_number, message)
    response = HTTParty.post(
      "#{phone_id_path}/messages",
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

    response = HTTParty.post(
      "#{phone_id_path}/messages",
      headers: api_headers,
      body: attachment_message_payload(phone_number, message, attachment, url).to_json
    )

    process_response(response, message)
  end

  def error_message(response)
    # https://developers.facebook.com/docs/whatsapp/cloud-api/support/error-codes/#sample-response
    parsed_response = response.parsed_response
    return unless parsed_response.is_a?(Hash)

    error = parsed_response['error']
    return error['message'] if error.is_a?(Hash)
    return error if error.present?

    parsed_response['message']
  end

  def template_body_parameters(template_info)
    template_body = {
      name: template_info[:name],
      language: {
        policy: 'deterministic',
        code: template_info[:lang_code]
      }
    }

    # Enhanced template parameters structure
    # Note: Legacy format support (simple parameter arrays) has been removed
    # in favor of the enhanced component-based structure that supports
    # headers, buttons, and authentication templates.
    #
    # Expected payload format from frontend:
    # {
    #   processed_params: {
    #     body: { '1': 'John', '2': '123 Main St' },
    #     header: {
    #       media_url: 'https://...',
    #       media_type: 'image',
    #       media_name: 'filename.pdf' # Optional, for document templates only
    #     },
    #     buttons: [{ type: 'url', parameter: 'otp123456' }]
    #   }
    # }
    # This gets transformed into WhatsApp API component format:
    # [
    #   { type: 'body', parameters: [...] },
    #   { type: 'header', parameters: [...] },
    #   { type: 'button', sub_type: 'url', parameters: [...] }
    # ]
    template_body[:components] = template_info[:parameters] if template_info[:parameters].present?

    template_body
  end

  def whatsapp_reply_context(message)
    reply_to = message.content_attributes[:in_reply_to_external_id]
    return nil if reply_to.blank?

    {
      message_id: reply_to
    }
  end

  def send_interactive_text_message(phone_number, message)
    payload = create_payload_based_on_items(message)

    response = HTTParty.post(
      "#{phone_id_path}/messages",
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

  private

  def attachment_message_payload(phone_number, message, attachment, url)
    type = %w[image audio video].include?(attachment.file_type) ? attachment.file_type : 'document'
    content = { link: url }
    content[:caption] = message.outgoing_content unless %w[audio sticker].include?(type)
    content[:filename] = attachment.file.filename.to_s if type == 'document'

    {
      messaging_product: 'whatsapp',
      context: whatsapp_reply_context(message),
      to: phone_number,
      type: type
    }.merge(type => content)
  end

  def meta_template_client
    @meta_template_client ||= Whatsapp::MetaTemplateApiClient.new(
      business_account_path: business_account_path,
      api_base_path: api_base_path,
      api_version: api_version,
      headers: api_headers
    )
  end

  def refresh_templates_after_mutation
    sync_templates
  rescue StandardError => e
    Rails.logger.warn("[WHATSAPP] Template changed in Meta, but local synchronization failed: #{e.message}")
  end
end
