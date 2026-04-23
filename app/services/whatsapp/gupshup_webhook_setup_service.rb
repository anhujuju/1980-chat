class Whatsapp::GupshupWebhookSetupService
  pattr_initialize [:channel!]

  def perform
    client = Whatsapp::GupshupPartnerApiClient.new(api_key)
    client.subscribe_webhook(app_id, callback_url, verify_token)
  rescue StandardError => e
    Rails.logger.error "[WHATSAPP-GUPSHUP] Webhook setup failed: #{e.message}"
    raise e
  end

  private

  def app_id
    channel.provider_config['app_id']
  end

  def api_key
    channel.provider_config['api_key']
  end

  def verify_token
    channel.provider_config['webhook_verify_token']
  end

  def callback_url
    "#{ENV.fetch('FRONTEND_URL', 'http://localhost:3000')}/webhooks/whatsapp/#{channel.phone_number}"
  end
end