require 'json'
require 'net/http'
require 'timeout'

class Messages::AudioTranscriptionService
  DEFAULT_MODEL = 'whisper-1'.freeze
  TRANSCRIPTION_TIMEOUT_SECONDS = 20

  pattr_initialize [:attachment!]

  def perform
    Timeout.timeout(TRANSCRIPTION_TIMEOUT_SECONDS) { transcribe }
  rescue Timeout::Error
    Rails.logger.warn("[Audio transcription] attachment=#{attachment.id} timed out")
    failure('Audio transcription timed out')
  end

  private

  def transcribe
    return failure('Attachment is not audio') unless attachment.audio?

    existing_transcription = attachment.meta&.[]('transcribed_text') || attachment.meta&.[](:transcribed_text)
    return success(existing_transcription) if existing_transcription.present?

    return failure('Audio file is missing') unless attachment.file.attached?
    return failure('OpenAI API key is missing') if api_key.blank?

    attachment.file.blob.open do |file|
      response = request_transcription(file)
      return handle_response(response)
    end
  rescue StandardError => e
    Rails.logger.warn("[Audio transcription] attachment=#{attachment.id} failed: #{e.message}")
    failure(e.message)
  end

  def request_transcription(file)
    request = Net::HTTP::Post.new(transcription_uri)
    request['Authorization'] = "Bearer #{api_key}"
    request.set_form(
      [
        ['model', model],
        ['file', file, { filename: attachment.file.filename.to_s, content_type: attachment.file.content_type }]
      ],
      'multipart/form-data'
    )

    Net::HTTP.start(
      transcription_uri.hostname,
      transcription_uri.port,
      use_ssl: true,
      open_timeout: 8,
      write_timeout: 15,
      read_timeout: 15
    ) do |http|
      http.request(request)
    end
  end

  def handle_response(response)
    parsed_response = JSON.parse(response.body)
    return failure(parsed_response['error'] || response.body) unless response.is_a?(Net::HTTPSuccess)

    transcription = parsed_response['text'].to_s.strip
    return failure('Empty transcription response') if transcription.blank?

    save_transcription(transcription)
    success(transcription)
  rescue JSON::ParserError
    failure(response.body)
  end

  def save_transcription(transcription)
    attachment.update!(meta: attachment.meta.to_h.merge('transcribed_text' => transcription))
  end

  def success(transcription)
    { success: true, transcription: transcription, transcriptions: transcription }
  end

  def failure(error)
    { success: false, error: error }
  end

  def transcription_uri
    @transcription_uri ||= URI("#{openai_endpoint}/v1/audio/transcriptions")
  end

  def openai_endpoint
    endpoint = ENV.fetch('OPENAI_API_BASE', nil).presence ||
               InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_ENDPOINT')&.value.presence ||
               'https://api.openai.com'
    endpoint.chomp('/')
  end

  def model
    ENV.fetch('OPENAI_AUDIO_TRANSCRIPTION_MODEL', DEFAULT_MODEL)
  end

  def api_key
    @api_key ||= ENV.fetch('OPENAI_API_KEY', nil).presence ||
                 InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_API_KEY')&.value.presence ||
                 openai_hook_api_key
  end

  def openai_hook_api_key
    Integrations::Hook.enabled.find_by(account: attachment.account, app_id: 'openai')&.settings&.[]('api_key')
  end
end
