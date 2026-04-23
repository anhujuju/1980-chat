class Whatsapp::IncomingMessageGupshupService < Whatsapp::IncomingMessageWhatsappCloudService
  private

  # Override media download to use Gupshup-specific auth (no "Bearer" prefix)
  def download_attachment_file(attachment_payload)
    url_response = HTTParty.get(
      inbox.channel.media_url(
        attachment_payload[:id],
        inbox.channel.provider_config['phone_number_id']
      ),
      headers: inbox.channel.api_headers
    )
    inbox.channel.authorization_error! if url_response.unauthorized?
    Down.download(url_response.parsed_response['url'], headers: inbox.channel.api_headers) if url_response.success?
  end
end