class Campaigns::AnalyticsService
  pattr_initialize [:account!, :campaign, :from, :to]

  def perform
    Campaigns::DeliveryBackfillService.new(account: account, campaigns: campaigns).perform

    {
      summary: summarize(deliveries),
      campaigns: campaigns.includes(:inbox).order(created_at: :desc).map { |item| campaign_payload(item) },
      timeline: timeline(deliveries)
    }
  end

  private

  def campaigns
    @campaigns ||= begin
      relation = campaign.present? ? account.campaigns.where(id: campaign.id) : account.campaigns
      relation = relation.where('COALESCE(campaigns.scheduled_at, campaigns.created_at) >= ?', parsed_from) if parsed_from.present?
      relation = relation.where('COALESCE(campaigns.scheduled_at, campaigns.created_at) <= ?', parsed_to) if parsed_to.present?
      relation
    end
  end

  def deliveries
    @deliveries ||= account.campaign_deliveries.where(campaign_id: campaigns.select(:id))
  end

  def summarize(relation)
    counts = delivery_counts(relation)
    counts.merge(delivery_rates(counts))
  end

  def delivery_counts(relation)
    {
      recipients: relation.count,
      pending: relation.where(sent_at: nil, failed_at: nil).count,
      sent: relation.where.not(sent_at: nil).where(failed_at: nil).count,
      delivered: relation.where.not(delivered_at: nil).count,
      read: relation.where.not(read_at: nil).count,
      failed: relation.where.not(failed_at: nil).count,
      responded: relation.where.not(responded_at: nil).count,
      ignored: relation.where.not(sent_at: nil).where(failed_at: nil, responded_at: nil).count
    }
  end

  def delivery_rates(counts)
    {
      delivery_rate: percentage(counts[:delivered], counts[:sent]),
      read_rate: percentage(counts[:read], counts[:sent]),
      response_rate: percentage(counts[:responded], counts[:sent])
    }
  end

  def campaign_payload(item)
    campaign_deliveries = deliveries.where(campaign_id: item.id)

    {
      id: item.display_id,
      title: item.title,
      status: item.campaign_status,
      campaign_type: item.campaign_type,
      channel: item.inbox.inbox_type,
      inbox: item.inbox.name,
      scheduled_at: item.scheduled_at,
      created_at: item.created_at,
      metrics: summarize(campaign_deliveries)
    }
  end

  def timeline(relation)
    relation.group('DATE(COALESCE(sent_at, campaign_deliveries.created_at))').order(Arel.sql('1 ASC')).count.map do |date, count|
      { date: date, recipients: count }
    end
  end

  def percentage(value, base)
    return 0.0 if base.zero?

    ((value.to_f / base) * 100).round(1)
  end

  def parsed_from
    @parsed_from ||= parse_time(from)&.beginning_of_day
  end

  def parsed_to
    @parsed_to ||= parse_time(to)&.end_of_day
  end

  def parse_time(value)
    Time.zone.parse(value.to_s) if value.present?
  rescue ArgumentError
    nil
  end
end
