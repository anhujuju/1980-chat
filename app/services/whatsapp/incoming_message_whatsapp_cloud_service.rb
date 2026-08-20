# https://docs.360dialog.com/whatsapp-api/whatsapp-api/media
# https://developers.facebook.com/docs/whatsapp/api/media/

class Whatsapp::IncomingMessageWhatsappCloudService < Whatsapp::IncomingMessageBaseService
  private

  def processed_params
    @processed_params ||= params[:entry].try(:first).try(:[], :changes).try(:first).try(:[], :value)
  end

  def download_attachment_file(attachment_payload)
    payload_media = download_payload_media(attachment_payload) if attachment_payload[:url].present?
    return payload_media if payload_media.present?

    media_response = HTTParty.get(
      inbox.channel.media_url(
        attachment_payload[:id],
        inbox.channel.provider_config['phone_number_id']
      ),
      headers: inbox.channel.api_headers
    )
    # This url response will be failure if the access token has expired.
    inbox.channel.authorization_error! if media_response.unauthorized?
    return unless media_response.success?

    media_url = extract_media_download_url(media_response)
    return response_body_as_file(media_response, attachment_payload) if media_url.blank? && media_binary_response?(media_response)
    return if media_url.blank?

    download_cloud_media_file(media_url, attachment_payload)
  rescue Down::Error, HTTParty::Error, SocketError, Errno::ECONNREFUSED, JSON::ParserError => e
    Rails.logger.error "[WHATSAPP] Cloud media download failed for #{attachment_payload[:id]}: #{e.class} #{e.message}"
    nil
  end

  def download_payload_media(attachment_payload)
    download_header_options.each do |headers|
      media_file = download_cloud_media_file(
        attachment_payload[:url],
        attachment_payload,
        headers,
        mark_authorization_error: false,
        source: 'webhook_payload'
      )
      return media_file if media_file.present?
    rescue Down::Error, HTTParty::Error, SocketError, Errno::ECONNREFUSED => e
      Rails.logger.warn "[WHATSAPP] Cloud payload media download failed for #{attachment_payload[:id]} #{headers_label(headers)}: #{e.class} #{e.message}"
    end

    nil
  end

  def download_cloud_media_file(media_url, attachment_payload, headers = inbox.channel.api_headers, mark_authorization_error: true, source: 'graph_media')
    binary_file = download_binary_media_url(media_url, attachment_payload, headers, mark_authorization_error: mark_authorization_error)
    return binary_file if binary_file.present?
  rescue Down::Error, SocketError, Errno::ECONNREFUSED => e
    Rails.logger.warn(
      "[WHATSAPP] Cloud media download failed for #{attachment_payload[:id]} " \
      "#{source} #{headers_label(headers)}: #{e.class} #{e.message}"
    )
    nil
  end

  def download_header_options
    [
      {},
      media_download_headers(inbox.channel.api_headers),
      inbox.channel.api_headers
    ].uniq
  end

  def headers_label(headers)
    return 'without auth' if headers.blank?

    "with #{headers.keys.join('+')}"
  end
end
