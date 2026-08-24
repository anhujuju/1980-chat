class Sms::OneoffSmsCampaignService
  pattr_initialize [:campaign!]

  def perform
    raise "Invalid campaign #{campaign.id}" if campaign.inbox.inbox_type != 'Sms' || !campaign.one_off?
    raise 'Completed Campaign' if campaign.completed?

    audience_label_ids = campaign.audience.select { |audience| audience['type'] == 'Label' }.pluck('id')
    audience_labels = campaign.account.labels.where(id: audience_label_ids).pluck(:title)
    process_audience(audience_labels)
    campaign.completed!
  end

  private

  delegate :inbox, to: :campaign
  delegate :channel, to: :inbox

  def process_audience(audience_labels)
    campaign.account.contacts.tagged_with(audience_labels, any: true).each do |contact|
      next if contact.phone_number.blank?

      delivery = build_delivery(contact)
      content = Liquid::CampaignTemplateService.new(campaign: campaign, contact: contact).call(campaign.message)
      send_message(to: contact.phone_number, content: content, delivery: delivery)
    end
  end

  def send_message(to:, content:, delivery:)
    provider_id = channel.send_text_message(to, content)
    delivery.mark_sent!(provider_id: provider_id)
  rescue StandardError => e
    delivery.mark_failed!(e.message)
    Rails.logger.error("[SMS Campaign #{campaign.id}] Failed to send to #{to}: #{e.message}")
  end

  def build_delivery(contact)
    campaign.campaign_deliveries.find_or_create_by!(recipient: contact.phone_number) do |delivery|
      delivery.account = campaign.account
      delivery.inbox = inbox
      delivery.contact = contact
    end
  end
end
