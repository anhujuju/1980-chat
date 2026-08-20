class Conversations::BulkPdfExportService
  pattr_initialize [:account!, :start_date, :end_date]

  def perform
    buffer = Zip::OutputStream.write_buffer do |zip|
      conversations.find_each do |conversation|
        zip.put_next_entry(filename_for(conversation))
        zip.write Conversations::PdfExportService.new(
          conversation: conversation,
          start_date: start_date,
          end_date: end_date
        ).perform
      end
    end

    buffer.rewind
    buffer.string
  end

  private

  def conversations
    scope = account.conversations.includes(:inbox, :contact, :assignee)
    scope = scope.joins(:messages).distinct if date_filter?
    scope = scope.where('messages.created_at >= ?', start_date) if start_date.present?
    scope = scope.where('messages.created_at <= ?', end_date) if end_date.present?
    scope.order(:display_id)
  end

  def filename_for(conversation)
    channel = conversation.inbox.inbox_type.to_s.parameterize.presence || 'channel'
    "conversation-#{conversation.display_id}-#{channel}.pdf"
  end

  def date_filter?
    start_date.present? || end_date.present?
  end
end
