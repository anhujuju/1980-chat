class Whatsapp::GupshupPartnerApiClient
  attr_reader :api_key

  def initialize(api_key)
    @api_key = api_key
  end

  def validate_app?(app_id)
    response = HTTParty.get("#{api_base_path}/partner/app/#{app_id}", headers: request_headers)
    response.success?
  end

  def subscribe_webhook(app_id, callback_url, verify_token)
    response = HTTParty.post(
      "#{api_base_path}/partner/app/#{app_id}/subscription",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(
        url: callback_url,
        modes: 'webhook',
        tag: 'chatwoot',
        verify_token: verify_token,
        version: 3
      )
    )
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

    # Gupshup v3 template response format may differ from Meta Cloud API
    # Normalize to the format expected by Chatwoot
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