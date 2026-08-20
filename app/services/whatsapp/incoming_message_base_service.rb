require 'tempfile'

# Mostly modeled after the intial implementation of the service based on 360 Dialog
# https://docs.360dialog.com/whatsapp-api/whatsapp-api/media
# https://developers.facebook.com/docs/whatsapp/api/media/
class Whatsapp::IncomingMessageBaseService
  include ::Whatsapp::IncomingMessageServiceHelpers

  pattr_initialize [:inbox!, :params!]

  def perform
    processed_params

    if processed_params.try(:[], :statuses).present?
      process_statuses
    elsif processed_params.try(:[], :messages).present?
      process_messages
    end
  end

  private

  def process_messages
    # We don't support reactions & ephemeral message now, we need to skip processing the message
    # if the webhook event is a reaction or an ephermal message or an unsupported message.
    return if unprocessable_message_type?(message_type)

    # Multiple webhook event can be received against the same message due to misconfigurations in the Meta
    # business manager account. While we have not found the core reason yet, the following line ensure that
    # there are no duplicate messages created.
    return if find_message_by_source_id(@processed_params[:messages].first[:id]) || message_under_process?

    cache_message_source_id_in_redis
    set_contact
    return unless @contact

    ActiveRecord::Base.transaction do
      set_conversation
      create_messages
      clear_message_source_id_from_redis
    end
  end

  def process_statuses
    return unless find_message_by_source_id(@processed_params[:statuses].first[:id])

    update_message_with_status(@message, @processed_params[:statuses].first)
  rescue ArgumentError => e
    Rails.logger.error "Error while processing whatsapp status update #{e.message}"
  end

  def update_message_with_status(message, status)
    message.status = status[:status]
    if status[:status] == 'failed' && status[:errors].present?
      error = status[:errors]&.first
      message.external_error = "#{error[:code]}: #{error[:title]}"
    end
    message.save!
  end

  def create_messages
    message = @processed_params[:messages].first
    log_error(message) && return if error_webhook_event?(message)

    process_in_reply_to(message)

    message_type == 'contacts' ? create_contact_messages(message) : create_regular_message(message)
  end

  def create_contact_messages(message)
    message[:contacts].each do |contact|
      create_message(contact)
      attach_contact(contact)
      @message.save!
    end
  end

  def create_regular_message(message)
    create_message(message)
    attach_files
    attach_location if message_type == 'location'
    @message.save!
  end

  def set_contact
    contact_params = @processed_params[:contacts]&.first
    return if contact_params.blank?

    waid = processed_waid(contact_params[:wa_id])

    contact_inbox = ::ContactInboxWithContactBuilder.new(
      source_id: waid,
      inbox: inbox,
      contact_attributes: { name: contact_params.dig(:profile, :name), phone_number: "+#{@processed_params[:messages].first[:from]}" }
    ).perform

    @contact_inbox = contact_inbox
    @contact = contact_inbox.contact

    # Update existing contact name if ProfileName is available and current name is just phone number
    update_contact_with_profile_name(contact_params)
  end

  def set_conversation
    # if lock to single conversation is disabled, we will create a new conversation if previous conversation is resolved
    @conversation = if @inbox.lock_to_single_conversation
                      @contact_inbox.conversations.last
                    else
                      @contact_inbox.conversations
                                    .where.not(status: :resolved).last
                    end
    return if @conversation

    @conversation = ::Conversation.create!(conversation_params)
  end

  def attach_files
    return if %w[text button interactive location contacts].include?(message_type)

    attachment_payload = @processed_params[:messages].first[message_type.to_sym]
    @message.content ||= attachment_payload[:caption]

    attachment_file = download_attachment_file(attachment_payload)
    if attachment_file.blank?
      @message.content ||= "WhatsApp #{message_type} attachment could not be downloaded"
      @message.content_attributes = (@message.content_attributes || {}).merge('media_error' => true)
      return
    end

    @message.attachments.new(
      account_id: @message.account_id,
      file_type: file_content_type(message_type),
      file: {
        io: attachment_file,
        filename: incoming_attachment_filename(attachment_file, attachment_payload),
        content_type: incoming_attachment_content_type(attachment_file, attachment_payload)
      }
    )
  rescue StandardError => e
    Rails.logger.error "[WHATSAPP] Failed to attach incoming media #{attachment_payload&.dig(:id)}: #{e.class} #{e.message}"
    @message.content ||= "WhatsApp #{message_type} attachment could not be downloaded"
    @message.content_attributes = (@message.content_attributes || {}).merge('media_error' => true, 'media_error_message' => e.message)
  end

  def extract_media_download_url(response)
    parsed_response = response.parsed_response
    parsed_response = JSON.parse(parsed_response) if parsed_response.is_a?(String) && parsed_response.strip.start_with?('{', '[')
    return unless parsed_response.is_a?(Hash)

    parsed_response['url'] || parsed_response.dig('media', 'url') || parsed_response.dig('data', 'url')
  rescue JSON::ParserError
    nil
  end

  def media_binary_response?(response)
    content_type = response.headers['content-type'].to_s
    return false if content_type.include?('json') || content_type.include?('text/')
    return false if response.body.to_s.lstrip.start_with?('{', '[', '<!DOCTYPE', '<html')

    response.success? && response.body.present?
  end

  def response_body_as_file(response, attachment_payload)
    content_type = response.headers['content-type'].to_s.presence || mime_type_from_payload(attachment_payload) || 'application/octet-stream'
    filename = attachment_payload[:filename].presence || "whatsapp-media-#{attachment_payload[:id]}#{extension_for_content_type(content_type)}"
    file = Tempfile.new(['whatsapp-media', File.extname(filename)])
    file.binmode
    file.write(response.body)
    file.rewind
    file.define_singleton_method(:original_filename) { filename }
    file.define_singleton_method(:content_type) { content_type }
    file
  end

  def download_binary_media_url(media_url, attachment_payload, headers = {}, mark_authorization_error: true)
    response = HTTParty.get(media_url, headers: media_download_headers(headers), follow_redirects: true)
    inbox.channel.authorization_error! if mark_authorization_error && response.respond_to?(:unauthorized?) && response.unauthorized?
    unless media_binary_response?(response)
      log_non_binary_media_response(media_url, attachment_payload, response)
      return
    end

    response_body_as_file(response, attachment_payload)
  rescue ArgumentError
    response = HTTParty.get(media_url, headers: media_download_headers(headers))
    inbox.channel.authorization_error! if mark_authorization_error && response.respond_to?(:unauthorized?) && response.unauthorized?
    unless media_binary_response?(response)
      log_non_binary_media_response(media_url, attachment_payload, response)
      return
    end

    response_body_as_file(response, attachment_payload)
  end

  def log_non_binary_media_response(media_url, attachment_payload, response)
    body_preview = response.body.to_s.squish.first(240)
    Rails.logger.warn(
      "[WHATSAPP] Media URL did not return binary attachment " \
      "media_id=#{attachment_payload[:id]} status=#{response.code} content_type=#{response.headers['content-type']} " \
      "host=#{URI.parse(media_url).host} body=#{body_preview}"
    )
  rescue URI::InvalidURIError
    Rails.logger.warn(
      "[WHATSAPP] Media URL did not return binary attachment " \
      "media_id=#{attachment_payload[:id]} status=#{response.code} content_type=#{response.headers['content-type']}"
    )
  end

  def media_download_headers(headers)
    headers.to_h.except('Content-Type', :content_type)
  end

  def mime_type_from_payload(attachment_payload)
    attachment_payload[:mime_type] || attachment_payload[:mimeType]
  end

  def incoming_attachment_filename(attachment_file, attachment_payload)
    payload_filename = attachment_payload[:filename].presence || attachment_payload[:file_name].presence
    file_filename = attachment_file.original_filename if attachment_file.respond_to?(:original_filename)
    payload_filename.presence || file_filename.presence || "whatsapp-media-#{attachment_payload[:id]}#{extension_for_content_type(incoming_attachment_content_type(attachment_file, attachment_payload))}"
  end

  def incoming_attachment_content_type(attachment_file, attachment_payload)
    payload_content_type = mime_type_from_payload(attachment_payload)
    file_content_type = attachment_file.content_type if attachment_file.respond_to?(:content_type)
    payload_content_type.presence || file_content_type.presence || 'application/octet-stream'
  end

  def extension_for_content_type(content_type)
    {
      'image/jpeg' => '.jpg',
      'image/png' => '.png',
      'image/webp' => '.webp',
      'video/mp4' => '.mp4',
      'audio/mpeg' => '.mp3',
      'audio/ogg' => '.ogg',
      'application/pdf' => '.pdf'
    }[content_type.to_s.split(';').first] || ''
  end

  def attach_location
    location = @processed_params[:messages].first[:location]
    location_name = location[:name] ? "#{location[:name]}, #{location[:address]}" : ''
    @message.attachments.new(
      account_id: @message.account_id,
      file_type: file_content_type(message_type),
      coordinates_lat: location[:latitude],
      coordinates_long: location[:longitude],
      fallback_title: location_name,
      external_url: location[:url]
    )
  end

  def create_message(message)
    @message = @conversation.messages.build(
      content: message_content(message),
      account_id: @inbox.account_id,
      inbox_id: @inbox.id,
      message_type: :incoming,
      sender: @contact,
      source_id: message[:id].to_s,
      in_reply_to_external_id: @in_reply_to_external_id
    )
  end

  def attach_contact(contact)
    phones = contact[:phones]
    phones = [{ phone: 'Phone number is not available' }] if phones.blank?

    name_info = contact[:name] || {}
    contact_meta = {
      firstName: name_info[:first_name],
      lastName: name_info[:last_name]
    }.compact

    phones.each do |phone|
      @message.attachments.new(
        account_id: @message.account_id,
        file_type: file_content_type(message_type),
        fallback_title: phone[:phone].to_s,
        meta: contact_meta
      )
    end
  end

  def update_contact_with_profile_name(contact_params)
    profile_name = contact_params.dig(:profile, :name)
    return if profile_name.blank?
    return if @contact.name == profile_name

    # Only update if current name exactly matches the phone number or formatted phone number
    return unless contact_name_matches_phone_number?

    @contact.update!(name: profile_name)
  end

  def contact_name_matches_phone_number?
    phone_number = "+#{@processed_params[:messages].first[:from]}"
    formatted_phone_number = TelephoneNumber.parse(phone_number).international_number
    @contact.name == phone_number || @contact.name == formatted_phone_number
  end
end
