class Whatsapp::MetaTemplateBuilder
  TEMPLATE_CATEGORIES = %w[AUTHENTICATION MARKETING UTILITY].freeze
  TEMPLATE_HEADER_FORMATS = %w[TEXT IMAGE VIDEO DOCUMENT].freeze
  TEMPLATE_BUTTON_TYPES = %w[PHONE_NUMBER QUICK_REPLY URL].freeze

  def initialize(template_params)
    @template_params = template_params.to_h.symbolize_keys
  end

  def create_payload
    validate!(creating: true)

    {
      name: template_params[:elementName].to_s.strip,
      language: template_params[:languageCode].to_s.strip,
      category: category,
      allow_category_change: truthy?(template_params[:allowTemplateCategoryChange]),
      components: components
    }
  end

  def update_payload
    validate!(creating: false)

    {
      category: category.presence,
      components: components
    }.compact
  end

  private

  attr_reader :template_params

  def components
    [header_component, body_component, footer_component, buttons_component].compact
  end

  def header_component
    return text_header_component if template_format == 'TEXT'
    return unless %w[IMAGE VIDEO DOCUMENT].include?(template_format)

    {
      type: 'HEADER',
      format: template_format,
      example: { header_handle: [media_handle] }
    }
  end

  def text_header_component
    header_text = template_params[:header].presence
    return if header_text.blank?

    component = { type: 'HEADER', format: 'TEXT', text: header_text }
    variables = variable_count(header_text)
    component[:example] = { header_text: sample_values(template_params[:exampleHeader], variables) } if variables.positive?
    component
  end

  def body_component
    body_text = template_params[:content].presence || template_params[:bodyText].presence || ''
    component = { type: 'BODY', text: body_text }
    variables = variable_count(body_text)
    component[:example] = { body_text: [sample_values(template_params[:example], variables)] } if variables.positive?
    component
  end

  def footer_component
    footer_text = template_params[:footer].presence
    return if footer_text.blank?

    { type: 'FOOTER', text: footer_text }
  end

  def buttons_component
    buttons = parsed_buttons
    return if buttons.blank?

    { type: 'BUTTONS', buttons: buttons.map { |button| build_button(button) } }
  end

  def parsed_buttons
    raw_buttons = template_params[:buttons]
    return [] if raw_buttons.blank?

    buttons = raw_buttons.is_a?(String) ? JSON.parse(raw_buttons) : Array(raw_buttons)
    raise ArgumentError, 'A template cannot contain more than 10 buttons' if buttons.length > 10

    buttons
  rescue JSON::ParserError
    raise ArgumentError, 'Buttons must be valid JSON'
  end

  def build_button(button)
    type = (button['type'] || button[:type]).to_s.upcase
    text = button['text'] || button[:text]
    validate_button!(type, text)

    result = { type: type, text: text }
    add_button_destination!(result, button)
    add_button_example!(result, button)
    result
  end

  def validate_button!(type, text)
    raise ArgumentError, 'Every template button requires a type and text' if type.blank? || text.blank?
    raise ArgumentError, "Unsupported template button type: #{type}" if TEMPLATE_BUTTON_TYPES.exclude?(type)
  end

  def add_button_destination!(result, button)
    return add_url_destination!(result, button) if result[:type] == 'URL'
    return unless result[:type] == 'PHONE_NUMBER'

    result[:phone_number] = button['phone_number'] || button[:phone_number]
    raise ArgumentError, 'Phone buttons require a phone number' if result[:phone_number].blank?
  end

  def add_url_destination!(result, button)
    result[:url] = button['url'] || button[:url]
    raise ArgumentError, 'URL buttons require a URL' if result[:url].blank?
  end

  def add_button_example!(result, button)
    example = button['example'] || button[:example]
    result[:example] = Array(example) if example.present? && result[:type] == 'URL'
  end

  def validate!(creating:)
    validate_identity! if creating
    validate_category!(creating)
    validate_format!
    raise ArgumentError, 'Template body is required' if template_params[:content].blank?

    validate_media_handle!
  end

  def validate_identity!
    name = template_params[:elementName].to_s
    raise ArgumentError, 'Template name is required' if name.blank?
    raise ArgumentError, 'Template name must contain only lowercase letters, numbers, and underscores' unless name.match?(/\A[a-z0-9_]+\z/)
    raise ArgumentError, 'Template language is required' if template_params[:languageCode].blank?
  end

  def validate_category!(creating)
    raise ArgumentError, 'Template category is required' if creating && category.blank?
    raise ArgumentError, 'Unsupported template category' if category.present? && TEMPLATE_CATEGORIES.exclude?(category)
    return unless category == 'AUTHENTICATION'

    raise ArgumentError, 'Authentication templates must be created in WhatsApp Manager and then synchronized'
  end

  def validate_format!
    return if TEMPLATE_HEADER_FORMATS.include?(template_format)

    raise ArgumentError, 'Unsupported template header format'
  end

  def validate_media_handle!
    return unless %w[IMAGE VIDEO DOCUMENT].include?(template_format)
    return if media_handle.present?

    raise ArgumentError, 'A Meta header handle is required for media templates'
  end

  def category
    template_params[:category].to_s.upcase
  end

  def template_format
    template_params[:templateType].to_s.upcase.presence || 'TEXT'
  end

  def media_handle
    template_params[:exampleHeader].presence || template_params[:mediaId].presence
  end

  def variable_count(text)
    text.to_s.scan(/\{\{\s*\d+\s*\}\}/).length
  end

  def sample_values(example_text, count)
    values = example_text.to_s.split(',').map(&:strip).reject(&:blank?)
    values += Array.new(count - values.length) { |index| "ejemplo_#{index + 1}" } if values.length < count
    values.first(count)
  end

  def truthy?(value)
    value == true || value.to_s == 'true' || value.to_s == '1'
  end
end
