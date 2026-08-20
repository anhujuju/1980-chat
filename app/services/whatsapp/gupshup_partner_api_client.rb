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
    # Step 1: Try setting the callback URL (non-blocking if it fails)
    set_callback(app_id, callback_url)

    # Step 2: Subscribe to v3 event format — this is the primary method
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

    # Step 3: Try enabling callback modes (deprecated endpoint, log but don't fail)
    set_callback_modes(app_id)

    response.success?
  end

  # Set Callback API: configure the callback URL for the app
  # Try both endpoints — the /callbackUrl endpoint is newer but may be deprecated,
  # and the /callback endpoint may require a different auth token.
  # Failures are logged but not raised since the subscription URL already works.
  def set_callback(app_id, callback_url)
    # Try newer endpoint first
    response = HTTParty.put(
      "#{api_base_path}/partner/app/#{app_id}/callbackUrl",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(
        callbackUrl: callback_url
      )
    )

    if response.success?
      Rails.logger.info "[GUPSHUP] set_callbackUrl succeeded for app #{app_id}"
      return response
    end

    Rails.logger.warn "[GUPSHUP] set_callbackUrl failed (#{response.code}), trying /callback endpoint"

    # Fallback to older endpoint
    response = HTTParty.put(
      "#{api_base_path}/partner/app/#{app_id}/callback",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(
        url: callback_url,
        directForwarding: true,
        notifyWithPhone: true
      )
    )

    unless response.success?
      Rails.logger.warn "[GUPSHUP] set_callback also failed: #{response.code} #{response.body}. " \
                        "The subscription URL will be used instead. Set the callback URL manually in the Gupshup Dashboard if needed."
    end

    response
  end

  # Update Inbound Events API (may be deprecated)
  def set_callback_modes(app_id)
    response = HTTParty.put(
      "#{api_base_path}/partner/app/#{app_id}/callback/mode",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(
        modes: 'DELIVERED,READ,SENT,DELETED,OTHERS,TEMPLATE,ACCOUNT'
      )
    )

    unless response.success?
      Rails.logger.warn "[GUPSHUP] set_callback_modes failed: #{response.code} #{response.body}"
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
      "#{api_base_path}/partner/app/#{app_id}/templates",
      headers: request_headers
    )
    return [] unless response.success?

    parse_templates(safe_parsed_response(response))
  end

  def create_template(app_id, template_params)
    response = HTTParty.post(
      "#{api_base_path}/partner/app/#{app_id}/templates",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(compact_form_params(template_params))
    )

    unless response.success?
      error_msg = error_message(response)
      raise "Gupshup template creation failed: #{error_msg}"
    end

    safe_parsed_response(response)
  end

  def update_template(app_id, template_id, template_params)
    response = HTTParty.put(
      "#{api_base_path}/partner/app/#{app_id}/templates/#{template_id}",
      headers: { 'Authorization' => api_key, 'Content-Type' => 'application/x-www-form-urlencoded' },
      body: URI.encode_www_form(compact_form_params(template_params))
    )

    unless response.success?
      error_msg = error_message(response)
      raise "Gupshup template update failed: #{error_msg}"
    end

    safe_parsed_response(response)
  end

  def delete_template(app_id, element_name, template_id)
    response = HTTParty.delete(
      "#{api_base_path}/partner/app/#{app_id}/template/#{element_name}/#{template_id}",
      headers: request_headers
    )

    unless response.success?
      error_msg = error_message(response)
      raise "Gupshup template deletion failed: #{error_msg}"
    end

    response.success?
  end

  private

  def api_base_path
    ENV.fetch('GUPSHUP_API_BASE_URL', 'https://partner.gupshup.io')
  end

  def request_headers
    { 'Authorization' => api_key, 'Content-Type' => 'application/json' }
  end

  def compact_form_params(params)
    params.to_h.each_with_object({}) do |(key, value), result|
      next if value.nil? || (value.respond_to?(:empty?) && value.empty?)

      result[key] = value.is_a?(Array) || value.is_a?(Hash) ? value.to_json : value
    end
  end

  def parse_templates(response_body)
    return [] if response_body.blank?

    templates = case response_body
                when Array
                  response_body
                when Hash
                  response_body['templates'] || response_body['data'] || []
                when String
                  parse_templates(JSON.parse(response_body))
                else
                  []
                end

    Array(templates).filter_map { |template| parse_single_template(template) }
  rescue JSON::ParserError
    Rails.logger.warn "[GUPSHUP] Could not parse templates response: #{response_body.to_s.first(500)}"
    []
  end

  def parse_single_template(template)
    return unless template.is_a?(Hash)

    container_meta = parse_container_meta(template)
    template_type = template['templateType'] || 'TEXT'
    status = template['status'] || 'APPROVED'

    components = if template['components'].present?
                   # Already in Meta-native format (v3 passthrough)
                   template['components']
                 else
                   build_components_from_meta(container_meta, template_type, template)
                 end

    {
      'id' => template['id'] || template['templateId'],
      'elementName' => template['elementName'] || template['name'] || template['templateName'],
      'name' => template['elementName'] || template['name'] || template['templateName'],
      'namespace' => template['namespace'],
      'language' => template_language(template),
      'languageCode' => template_language(template),
      'category' => template['category'] || determine_category(template_type, template),
      'templateType' => template_type,
      'status' => status,
      'components' => components,
      'bodyText' => container_meta&.dig('data') || template['data'] || template['bodyText'],
      'createdOn' => template['createdOn'],
      'modifiedOn' => template['modifiedOn']
    }
  end

  def parse_container_meta(template)
    raw = template['containerMeta']
    return nil if raw.blank?

    raw.is_a?(String) ? JSON.parse(raw) : raw
  rescue JSON::ParserError
    nil
  end

  def build_components_from_meta(meta, template_type, template)
    components = []

    if meta.present?
      # HEADER component
      if meta['header'].present?
        if %w[IMAGE VIDEO DOCUMENT].include?(template_type)
          components << { 'type' => 'HEADER', 'format' => template_type, 'text' => meta['header'] }
        else
          components << { 'type' => 'HEADER', 'format' => 'TEXT', 'text' => meta['header'] }
        end
      elsif %w[IMAGE VIDEO DOCUMENT].include?(template_type)
        components << { 'type' => 'HEADER', 'format' => template_type }
      end

      # BODY component
      body_text = meta['data'] || template['data']
      components << { 'type' => 'BODY', 'text' => body_text } if body_text.present?

      # FOOTER component
      components << { 'type' => 'FOOTER', 'text' => meta['footer'] } if meta['footer'].present?

      # BUTTONS component
      if meta['buttons'].is_a?(Array) && meta['buttons'].any?
        components << { 'type' => 'BUTTONS', 'buttons' => meta['buttons'] }
      end

      # CAROUSEL cards
      if meta['cards'].is_a?(Array) && meta['cards'].any?
        components << { 'type' => 'CAROUSEL', 'cards' => meta['cards'] }
      end
    else
      # Fallback when no containerMeta: use top-level fields
      body_text = template['data'] || template['bodyText']
      components << { 'type' => 'BODY', 'text' => body_text } if body_text.present?
    end

    components
  end

  def determine_category(template_type, template)
    template['category'].presence || 'UTILITY'
  end

  def template_language(template)
    language = template['language']
    return language['code'] if language.is_a?(Hash)

    template['languageCode'] || language
  end

  def error_message(response)
    parsed_response = safe_parsed_response(response)
    return response.body unless parsed_response.is_a?(Hash)

    message = parsed_response['message']
    return message['message'] if message.is_a?(Hash)
    return message if message.present?

    error = parsed_response['error']
    return error['message'] if error.is_a?(Hash)
    return error if error.present?

    response.body
  end

  def safe_parsed_response(response)
    parsed_response = response.parsed_response
    return JSON.parse(parsed_response) if parsed_response.is_a?(String) && parsed_response.strip.start_with?('{', '[')

    parsed_response
  rescue JSON::ParserError
    response.body
  end
end
