class Whatsapp::IncomingMessageGupshupService < Whatsapp::IncomingMessageWhatsappCloudService
  private

  # Override media download to use Gupshup-specific auth (no "Bearer" prefix)
  def download_attachment_file(attachment_payload)
    payload_url = attachment_payload[:url]
    payload_media = download_payload_media(payload_url, attachment_payload) if payload_url.present?
    return payload_media if payload_media.present?

    media = download_gupshup_media_endpoint(attachment_payload)
    return media if media.present?

    media_response = HTTParty.get(
      inbox.channel.media_url(
        attachment_payload[:id],
        inbox.channel.provider_config['phone_number_id']
      ),
      headers: inbox.channel.api_headers
    )
    inbox.channel.authorization_error! if media_response.unauthorized?
    return unless media_response.success?

    media_url = extract_media_download_url(media_response)
    return response_body_as_file(media_response, attachment_payload) if media_url.blank? && media_binary_response?(media_response)
    return if media_url.blank?

    download_media_url(media_url, attachment_payload)
  rescue Down::Error, HTTParty::Error, SocketError, Errno::ECONNREFUSED, JSON::ParserError => e
    Rails.logger.error "[WHATSAPP] Gupshup media download failed for #{attachment_payload[:id]}: #{e.class} #{e.message}"
    nil
  end

  def download_payload_media(payload_url, attachment_payload)
    errors = []
    candidate_urls(payload_url).each do |url|
      download_header_options.each do |headers|
        media_file = download_gupshup_media_file(url, attachment_payload, headers)
        return media_file if valid_downloaded_media?(media_file)

        errors << "#{url} #{headers_label(headers)}: invalid content-type #{downloaded_media_content_type(media_file)}"
        discard_media_file(media_file)
      rescue Down::Error, HTTParty::Error, SocketError, Errno::ECONNREFUSED => e
        errors << "#{url} #{headers_label(headers)}: #{e.class} #{e.message}"
      end
    end

    Rails.logger.error "[WHATSAPP] Gupshup payload media download failed for #{attachment_payload[:id]}: #{errors.join(' | ')}"
    nil
  end

  def candidate_urls(payload_url)
    [payload_url, gupshup_download_url(payload_url)].compact.uniq
  end

  def download_gupshup_media_endpoint(attachment_payload)
    download_media_url(
      inbox.channel.media_url(
        attachment_payload[:id],
        inbox.channel.provider_config['phone_number_id']
      ),
      attachment_payload
    )
  end

  def download_media_url(media_url, attachment_payload)
    errors = []
    download_header_options.reject(&:blank?).each do |headers|
      media_file = download_gupshup_media_file(media_url, attachment_payload, headers)
      return media_file if valid_downloaded_media?(media_file)

      errors << "#{media_url} #{headers_label(headers)}: invalid content-type #{downloaded_media_content_type(media_file)}"
      discard_media_file(media_file)
    rescue Down::Error, HTTParty::Error, SocketError, Errno::ECONNREFUSED => e
      errors << "#{media_url} #{headers_label(headers)}: #{e.class} #{e.message}"
    end

    Rails.logger.error "[WHATSAPP] Gupshup media endpoint download failed for #{attachment_payload[:id]}: #{errors.join(' | ')}"
    nil
  end

  def download_gupshup_media_file(media_url, attachment_payload, headers)
    Down.download(media_url, headers: media_download_headers(headers))
  rescue Down::Error, SocketError, Errno::ECONNREFUSED => e
    Rails.logger.warn "[WHATSAPP] Gupshup media Down.download failed for #{attachment_payload[:id]}, trying binary fallback #{headers_label(headers)}: #{e.class} #{e.message}"
    download_binary_media_url(media_url, attachment_payload, headers)
  end

  def gupshup_download_url(payload_url)
    uri = URI.parse(payload_url)
    query = Rack::Utils.parse_nested_query(uri.query)
    query['download'] = 'true' if query.key?('download')
    uri.query = query.present? ? query.to_query : nil
    uri.to_s
  rescue URI::InvalidURIError
    payload_url
  end

  def download_headers
    inbox.channel.api_headers.except('Content-Type')
  end

  def download_header_options
    token = inbox.channel.provider_config['api_key'].to_s
    [
      {},
      download_headers,
      { 'token' => token },
      { 'Authorization' => token },
      { 'Authorization' => "Bearer #{token}" },
      { 'apikey' => token }
    ].reject { |headers| headers.values.any?(&:blank?) }.uniq
  end

  def valid_downloaded_media?(media_file)
    return false if media_file.blank?

    content_type = downloaded_media_content_type(media_file)
    return false if content_type.include?('json') || content_type.include?('text/html') || content_type.include?('text/plain')

    true
  end

  def downloaded_media_content_type(media_file)
    return '' unless media_file.respond_to?(:content_type)

    media_file.content_type.to_s.downcase
  end

  def discard_media_file(media_file)
    return unless media_file.respond_to?(:close!)

    media_file.close!
  rescue StandardError
    nil
  end

  def headers_label(headers)
    return 'without auth' if headers.blank?

    "with #{headers.keys.join('+')}"
  end
end
