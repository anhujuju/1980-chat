require 'tempfile'
require 'mini_magick'

class Conversations::PdfExportService
  FONT_REGULAR_PATHS = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf'
  ].freeze

  FONT_BOLD_PATHS = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'
  ].freeze

  pattr_initialize [:conversation!, :start_date, :end_date]

  def perform
    pdf = Prawn::Document.new(page_size: 'A4', margin: 36)
    setup_font(pdf)
    render_header(pdf)
    render_messages(pdf)
    pdf.render
  ensure
    cleanup_converted_images
  end

  private

  def setup_font(pdf)
    regular = FONT_REGULAR_PATHS.find { |path| File.exist?(path) }
    bold = FONT_BOLD_PATHS.find { |path| File.exist?(path) } || regular
    return unless regular

    pdf.font_families.update('ExportFont' => { normal: regular, bold: bold })
    pdf.font('ExportFont')
    @unicode_font = true
  end

  def render_header(pdf)
    pdf.text safe_text("Conversation ##{conversation.display_id}"), size: 18, style: :bold
    pdf.move_down 8

    metadata_rows.each do |label, value|
      pdf.text "<b>#{safe_text(label)}:</b> #{safe_text(value)}", inline_format: true, size: 9
    end

    pdf.move_down 14
    pdf.stroke_horizontal_rule
    pdf.move_down 10
  end

  def metadata_rows
    [
      ['Account', conversation.account.name],
      ['Channel', channel_name],
      ['Inbox', conversation.inbox.name],
      ['Contact', contact_name],
      ['Contact email', conversation.contact.email],
      ['Contact phone', conversation.contact.phone_number],
      ['Assignee', conversation.assignee&.name],
      ['Status', conversation.status],
      ['Priority', conversation.priority],
      ['Labels', conversation.label_list.join(', ')],
      ['Export range', export_range_label],
      ['Created at', format_time(conversation.created_at)],
      ['Last activity', format_time(conversation.last_activity_at)]
    ].reject { |_label, value| value.blank? }
  end

  def render_messages(pdf)
    messages.each do |message|
      pdf.start_new_page if pdf.cursor < 140
      render_message(pdf, message)
    end
  end

  def render_message(pdf, message)
    header = [
      message.message_type,
      sender_name(message),
      format_time(message.created_at)
    ].compact_blank.join(' | ')

    pdf.text safe_text(header), size: 9, style: :bold
    pdf.move_down 4
    render_content(pdf, message)
    render_attachments(pdf, message)
    pdf.move_down 10
    pdf.stroke_color 'DDDDDD'
    pdf.stroke_horizontal_rule
    pdf.stroke_color '000000'
    pdf.move_down 10
  end

  def render_content(pdf, message)
    if message.voice_call?
      render_voice_call_content(pdf, message)
      return
    end

    content = message.content.presence || content_summary(message)
    pdf.text safe_text(strip_html(content)), size: 10, leading: 3 if content.present?
  end

  def render_voice_call_content(pdf, message)
    rows = voice_call_rows(message)
    if rows.blank?
      pdf.text safe_text('Voice call'), size: 10, leading: 3
      return
    end

    pdf.text safe_text('Call record'), size: 10, style: :bold
    pdf.move_down 4
    rows.each do |label, value|
      pdf.text "<b>#{safe_text(label)}:</b> #{safe_text(value)}", inline_format: true, size: 9, leading: 3
    end
  end

  def render_attachments(pdf, message)
    message.attachments.each do |attachment|
      pdf.move_down 6
      pdf.text safe_text(attachment_label(attachment)), size: 9, style: :bold
      render_image_attachment(pdf, attachment) if image_attachment?(attachment)
      render_audio_transcription(pdf, attachment) if attachment.audio?
    end
  end

  def render_image_attachment(pdf, attachment)
    return unless attachment.file.attached?

    attachment.file.blob.open do |file|
      pdf.move_down 4
      pdf.image image_path_for_pdf(file.path, attachment), fit: [460, 260]
    end
  rescue StandardError => e
    Rails.logger.warn("[Conversation PDF #{conversation.id}] Could not embed attachment #{attachment.id}: #{e.message}")
    pdf.text safe_text("Image preview unavailable. Link: #{attachment.download_url.presence || attachment.file_url}"), size: 8
  end

  def render_audio_transcription(pdf, attachment)
    transcription = audio_transcription(attachment)
    return if transcription.blank?

    pdf.move_down 4
    pdf.text safe_text('Transcription:'), size: 9, style: :bold
    pdf.move_down 2
    pdf.text safe_text(strip_html(transcription)), size: 9, leading: 3
  end

  def attachment_label(attachment)
    if attachment.file.attached?
      file = attachment.file
      "Attachment: #{file.filename} (#{attachment.file_type}, #{file.content_type}, #{file.byte_size} bytes)"
    else
      "Attachment: #{attachment.file_type} #{attachment.external_url}"
    end
  end

  def image_attachment?(attachment)
    attachment.image? && attachment.file.attached? && attachment.file.content_type.to_s.start_with?('image/')
  end

  def image_path_for_pdf(path, attachment)
    return path if prawn_supported_image?(attachment.file.content_type)

    convert_image_for_pdf(path)
  end

  def prawn_supported_image?(content_type)
    content_type.to_s.in?(%w[image/png image/jpeg image/jpg])
  end

  def convert_image_for_pdf(path)
    converted_file = Tempfile.new(['conversation-pdf-image', '.png'])
    converted_file.binmode
    image = MiniMagick::Image.open(path)
    image.format('png')
    image.write(converted_file.path)
    converted_file.close
    @converted_images ||= []
    @converted_images << converted_file
    converted_file.path
  end

  def audio_transcription(attachment)
    existing_transcription = attachment.meta&.[]('transcribed_text') || attachment.meta&.[](:transcribed_text)
    return existing_transcription if existing_transcription.present?

    return unless defined?(Messages::AudioTranscriptionService)

    result = Messages::AudioTranscriptionService.new(attachment).perform
    return result[:transcription] if result.is_a?(Hash) && result[:success]
    return result[:transcriptions] if result.is_a?(Hash) && result[:success]

    nil
  rescue StandardError => e
    Rails.logger.warn("[Conversation PDF #{conversation.id}] Could not transcribe audio attachment #{attachment.id}: #{e.message}")
    nil
  end

  def cleanup_converted_images
    @converted_images&.each do |file|
      file.close unless file.closed?
      file.unlink
    rescue StandardError
      nil
    end
  end

  def content_summary(message)
    return 'Message without text content' if message.attachments.present?
    return 'Voice call' if message.voice_call?

    message.content_type
  end

  def messages
    @messages ||= begin
      scope = conversation.messages.includes(:sender, attachments: { file_attachment: :blob })
      scope = scope.where('messages.created_at >= ?', start_date) if start_date.present?
      scope = scope.where('messages.created_at <= ?', end_date) if end_date.present?
      scope.order(:created_at)
    end
  end

  def export_range_label
    return if start_date.blank? && end_date.blank?

    from = start_date.present? ? format_time(start_date) : 'Beginning'
    to = end_date.present? ? format_time(end_date) : 'Now'
    "#{from} - #{to}"
  end

  def channel_name
    conversation.inbox.inbox_type.presence || conversation.inbox.channel_type
  end

  def contact_name
    conversation.contact.name.presence || conversation.contact.email.presence || conversation.contact.phone_number
  end

  def voice_call_rows(message)
    data = voice_call_data(message)
    [
      ['Direction', voice_call_direction(data, message)],
      ['Status', voice_call_status(data)],
      ['From', voice_call_from_number(data, message)],
      ['To', voice_call_to_number(data, message)],
      ['Duration', format_duration(voice_call_duration(data))],
      ['Started at', format_timestamp(voice_call_started_at(data))],
      ['Ended at', format_timestamp(voice_call_ended_at(data))],
      ['Call ID', data_value(data, 'call_sid', 'call_id', 'CallSid')]
    ].reject { |_label, value| value.blank? }
  end

  def voice_call_data(message)
    data = message.content_attributes.to_h
    data = data['data'].to_h if data['data'].is_a?(Hash)

    conversation_attrs = conversation.additional_attributes.to_h
    data.merge(conversation_attrs.slice(
                 'call_direction',
                 'call_status',
                 'call_duration',
                 'call_started_at',
                 'call_ended_at',
                 'conference_sid'
               ))
  end

  def voice_call_direction(data, message)
    direction = data_value(data, 'call_direction', 'direction')
    direction.presence || (message.outgoing? ? 'outbound' : 'inbound')
  end

  def voice_call_status(data)
    data_value(data, 'status', 'call_status', 'state', 'CallState')
  end

  def voice_call_from_number(data, message)
    data_value(data, 'from_number', 'from', 'From') ||
      (voice_call_direction(data, message) == 'outbound' ? inbox_phone_number : contact_phone_number)
  end

  def voice_call_to_number(data, message)
    data_value(data, 'to_number', 'to', 'To') ||
      (voice_call_direction(data, message) == 'outbound' ? contact_phone_number : inbox_phone_number)
  end

  def voice_call_duration(data)
    data_value(data, 'duration', 'call_duration', 'Duration', 'CallDuration')
  end

  def voice_call_started_at(data)
    data_value(data, 'call_started_at', 'started_at', 'answered_at') ||
      data.dig('meta', 'started_at') ||
      data.dig('meta', 'answered_at')
  end

  def voice_call_ended_at(data)
    data_value(data, 'call_ended_at', 'ended_at') || data.dig('meta', 'ended_at')
  end

  def data_value(data, *keys)
    keys.filter_map { |key| data[key].presence }.first
  end

  def contact_phone_number
    conversation.contact&.phone_number
  end

  def inbox_phone_number
    conversation.inbox&.channel&.try(:phone_number)
  end

  def sender_name(message)
    message.sender&.try(:name).presence || message.sender&.try(:available_name).presence || 'System'
  end

  def format_time(value)
    value&.in_time_zone&.strftime('%Y-%m-%d %H:%M:%S %Z')
  end

  def format_timestamp(value)
    return if value.blank?

    time = if value.to_s.match?(/\A\d+\z/)
             Time.zone.at(value.to_i)
           else
             Time.zone.parse(value.to_s)
           end
    format_time(time)
  rescue ArgumentError, TypeError
    value
  end

  def format_duration(value)
    return if value.blank?

    seconds = value.to_i
    return if seconds.negative?

    minutes = seconds / 60
    remaining_seconds = seconds % 60
    "#{minutes}:#{remaining_seconds.to_s.rjust(2, '0')} (#{seconds} seconds)"
  end

  def strip_html(value)
    ActionView::Base.full_sanitizer.sanitize(value.to_s)
  end

  def safe_text(value)
    text = value.to_s
    return text if @unicode_font

    text.encode('Windows-1252', invalid: :replace, undef: :replace, replace: '?').encode('UTF-8')
  end
end
