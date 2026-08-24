class Twilio::OneoffSmsCampaignService
  pattr_initialize [:campaign!]

  def perform
    raise "Invalid campaign #{campaign.id}" if campaign.inbox.inbox_type != 'Twilio SMS' || !campaign.one_off?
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
      send_message(contact: contact, content: content, delivery: delivery)
    end
  end

  def send_message(contact:, content:, delivery:)
    provider_message = channel.send_message(to: contact.phone_number, body: content)
    delivery.mark_sent!(provider_id: provider_message_id(provider_message))
  rescue Twilio::REST::TwilioError, Twilio::REST::RestError => e
    mark_failed(contact: contact, delivery: delivery, error: e)
  end

  def provider_message_id(provider_message)
    provider_message.respond_to?(:sid) ? provider_message.sid : provider_message
  end

  def mark_failed(contact:, delivery:, error:)
    delivery.mark_failed!(error.message, code: error.respond_to?(:code) ? error.code : nil)
    Rails.logger.error("[Twilio Campaign #{campaign.id}] Failed to send to #{contact.phone_number}: #{error.message}")
  end

  def build_delivery(contact)
    campaign.campaign_deliveries.find_or_create_by!(recipient: contact.phone_number) do |delivery|
      delivery.account = campaign.account
      delivery.inbox = inbox
      delivery.contact = contact
    end
  end
end
