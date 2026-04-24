class Whatsapp::GupshupWebhookSetupService
  pattr_initialize [:channel!]

  def perform
    raise 'Missing app_id' if app_id.blank?
    raise 'Missing api_key' if api_key.blank?

    client = Whatsapp::GupshupPartnerApiClient.new(api_key)
    result = client.subscribe_webhook(app_id, callback_url, verify_token)

    unless result
      Rails.logger.error "[WHATSAPP-GUPSHUP] Webhook subscription failed for app #{app_id}, callback: #{callback_url}"
      raise 'Gupshup webhook subscription failed'
    end

    Rails.logger.info "[WHATSAPP-GUPSHUP] Webhook setup successful for app #{app_id}, callback: #{callback_url}"
    result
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