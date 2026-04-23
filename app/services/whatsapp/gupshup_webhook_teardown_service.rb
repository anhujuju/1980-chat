class Whatsapp::GupshupWebhookTeardownService
  pattr_initialize [:channel!]

  def perform
    return unless app_id.present? && api_key.present?

    client = Whatsapp::GupshupPartnerApiClient.new(api_key)
    client.unsubscribe_webhook(app_id)
  rescue StandardError => e
    Rails.logger.error "[WHATSAPP-GUPSHUP] Webhook teardown failed: #{e.message}"
  end

  private

  def app_id
    channel.provider_config['app_id']
  end

  def api_key
    channel.provider_config['api_key']
  end
end