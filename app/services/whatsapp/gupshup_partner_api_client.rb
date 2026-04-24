class Whatsapp::GupshupPartnerApiClient
  attr_reader :api_key

  def initialize(api_key)
    @api_key = api_key
  end

  def validate_app?(app_id)
    response = HTTParty.get("#{api_base_path}/partner/app/#{app_id}", headers: request_headers)
    response.success?
  end

  # Set Subscription API v3: subscribe to receive WhatsApp events in v3 (Meta passthrough) format
  # https://partner-docs.gupshup.io/reference/setsubscription-api-v3
  def subscribe_webhook(app_id, callback_url, _verify_token = nil)
    # Step 1: Set the callback URL via the Callback API
    callback_response = set_callback(app_id, callback_url)
    unless callback_response.success?
      Rails.logger.error "[GUPSHUP] set_callback failed: #{callback_response.code} #{callback_response.body}"
    end

    # Step 2: Subscribe to v3 event format
    response = HTTParty.post(
      "#{api_base_path}/partner/app/#{app_id}/subscription",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(
        url: callback_url,
        modes: 'MESSAGE',
        tag: 'chatwoot',
        version: 3,
        showOnUI: true
      )
    )

    unless response.success?
      Rails.logger.error "[GUPSHUP] subscribe_webhook failed: #{response.code} #{response.body}"
    end

    # Step 3: Enable inbound message events on the callback
    set_callback_modes(app_id)

    response.success?
  end

  # Set Callback API: configure the callback URL for the app
  # https://partner-docs.gupshup.io/reference/put_partner-app-appid-callback
  def set_callback(app_id, callback_url)
    HTTParty.put(
      "#{api_base_path}/partner/app/#{app_id}/callback",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(
        url: callback_url,
        directForwarding: true,
        notifyWithPhone: true
      )
    )
  end

  # Update Inbound Events API: select which events to receive on the callback URL
  # https://partner-docs.gupshup.io/reference/put_partner-app-appid-callback-mode
  def set_callback_modes(app_id)
    response = HTTParty.put(
      "#{api_base_path}/partner/app/#{app_id}/callback/mode",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(
        modes: 'DELIVERED,READ,SENT,DELETED,OTHERS,TEMPLATE,ACCOUNT'
      )
    )

    unless response.success?
      Rails.logger.error "[GUPSHUP] set_callback_modes failed: #{response.code} #{response.body}"
    end

    response.success?
  end

  def unsubscribe_webhook(app_id)
    response = HTTParty.delete(
      "#{api_base_path}/partner/app/#{app_id}/subscription",
      headers: request_headers
    )
    response.success?
  end

  def fetch_templates(app_id)
    response = HTTParty.get(
      "#{api_base_path}/partner/app/#{app_id}/v3/template",
      headers: request_headers
    )
    return [] unless response.success?

    parse_templates(response.parsed_response)
  end

  private

  def api_base_path
    ENV.fetch('GUPSHUP_API_BASE_URL', 'https://partner.gupshup.io')
  end

  def request_headers
    { 'Authorization' => api_key, 'Content-Type' => 'application/json' }
  end

  def parse_templates(response_body)
    return [] if response_body.blank?

    templates = response_body.dig('templates') || response_body.dig('data') || []
    templates.map do |template|
      {
        'name' => template['name'] || template['templateName'],
        'language' => template.dig('language', 'code') || template['languageCode'] || template['language'],
        'category' => template['category'] || template['templateType'],
        'status' => template['status'] || 'APPROVED',
        'components' => template['components'] || build_components_from_template(template)
      }
    end
  end

  def build_components_from_template(template)
    components = []
    if template['bodyText'].present?
      components << {
        'type' => 'BODY',
        'text' => template['bodyText']
      }
    end
    components
  end
end