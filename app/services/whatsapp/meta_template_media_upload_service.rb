class Whatsapp::MetaTemplateMediaUploadService
  MEDIA_RULES = {
    'IMAGE' => { content_types: %w[image/jpeg image/png], max_size: 5.megabytes },
    'VIDEO' => { content_types: %w[video/mp4], max_size: 16.megabytes },
    'DOCUMENT' => { content_types: %w[application/pdf], max_size: 100.megabytes }
  }.freeze

  def initialize(access_token:, app_id:, api_base_path:, api_version:)
    @access_token = access_token
    @app_id = app_id
    @api_base_path = api_base_path
    @api_version = api_version
  end

  def perform(file, template_type)
    rule = validate!(file, template_type)
    session_id = create_upload_session(file)
    handle = upload_file(session_id, file)

    {
      handle: handle,
      filename: file.original_filename,
      content_type: rule[:content_types].include?(file.content_type) ? file.content_type : nil
    }.compact
  end

  private

  attr_reader :access_token, :app_id, :api_base_path, :api_version

  def validate!(file, template_type)
    raise ArgumentError, 'WhatsApp App ID is not configured' if app_id.blank?
    raise ArgumentError, 'A media file is required' if file.blank?

    rule = MEDIA_RULES[template_type.to_s.upcase]
    raise ArgumentError, 'Unsupported media template type' if rule.blank?

    raise ArgumentError, "Unsupported #{template_type.to_s.downcase} file type" unless rule[:content_types].include?(file.content_type)
    raise ArgumentError, "The media file exceeds the #{rule[:max_size] / 1.megabyte} MB limit" if file.size > rule[:max_size]

    rule
  end

  def create_upload_session(file)
    response = HTTParty.post(
      "#{api_base_path}/#{api_version}/#{app_id}/uploads",
      headers: { 'Authorization' => "Bearer #{access_token}" },
      query: {
        file_length: file.size,
        file_type: file.content_type,
        file_name: file.original_filename
      }
    )
    raise_api_error(response, 'session creation') unless response.success?

    response['id'].presence || raise(ArgumentError, 'Meta did not return an upload session')
  end

  def upload_file(session_id, file)
    file.rewind
    response = HTTParty.post(
      "#{api_base_path}/#{api_version}/#{session_id}",
      headers: {
        'Authorization' => "OAuth #{access_token}",
        'Content-Type' => 'application/octet-stream',
        'file_offset' => '0'
      },
      body: file.read
    )
    raise_api_error(response, 'file upload') unless response.success?

    response['h'].presence || raise(ArgumentError, 'Meta did not return a media handle')
  ensure
    file.rewind
  end

  def raise_api_error(response, action)
    parsed_response = response.parsed_response
    error = parsed_response['error'] if parsed_response.is_a?(Hash)
    message = error.is_a?(Hash) ? error['message'] : error
    message ||= parsed_response['message'] if parsed_response.is_a?(Hash)
    raise "WhatsApp template media #{action} failed: #{message.presence || response.body}"
  end
end
