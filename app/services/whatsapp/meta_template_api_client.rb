class Whatsapp::MetaTemplateApiClient
  TEMPLATE_FIELDS = %w[
    id name status category language components parameter_format rejected_reason quality_score
  ].join(',').freeze

  def initialize(business_account_path:, api_base_path:, api_version:, headers:)
    @business_account_path = business_account_path
    @api_base_path = api_base_path
    @api_version = api_version
    @headers = headers
  end

  def fetch_templates(url = nil)
    response = HTTParty.get(url || templates_url, headers: headers)
    raise_api_error(response, 'sync') unless response.success?

    templates = response['data'] || []
    next_page = response.dig('paging', 'next')
    next_page.present? ? templates + fetch_templates(next_page) : templates
  end

  def create(template_params)
    response = HTTParty.post(
      templates_path,
      headers: headers,
      body: Whatsapp::MetaTemplateBuilder.new(template_params).create_payload.to_json
    )
    raise_api_error(response, 'creation') unless response.success?

    response.parsed_response
  end

  def update(template_id, template_params)
    response = HTTParty.post(
      "#{api_base_path}/#{api_version}/#{template_id}",
      headers: headers,
      body: Whatsapp::MetaTemplateBuilder.new(template_params).update_payload.to_json
    )
    raise_api_error(response, 'update') unless response.success?

    response.parsed_response
  end

  def delete(element_name, template_id = nil)
    query = { name: element_name }
    query[:hsm_id] = template_id if template_id.present?
    response = HTTParty.delete(templates_path, headers: headers, query: query)
    raise_api_error(response, 'deletion') unless response.success?

    response.parsed_response.presence || response.success?
  end

  def valid_credentials?
    HTTParty.get(templates_path, headers: headers, query: { limit: 1 }).success?
  end

  private

  attr_reader :business_account_path, :api_base_path, :api_version, :headers

  def templates_path
    "#{business_account_path}/message_templates"
  end

  def templates_url
    "#{templates_path}?fields=#{TEMPLATE_FIELDS}"
  end

  def raise_api_error(response, action)
    parsed_response = response.parsed_response
    error = parsed_response['error'] if parsed_response.is_a?(Hash)
    message = error.is_a?(Hash) ? error['message'] : error
    message ||= parsed_response['message'] if parsed_response.is_a?(Hash)
    raise "WhatsApp Cloud template #{action} failed: #{message.presence || response.body}"
  end
end
