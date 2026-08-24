class Email::OneoffCampaignService
  pattr_initialize [:campaign!]

  def perform
    raise "Invalid campaign #{campaign.id}" if campaign.inbox.inbox_type != 'Email' || !campaign.one_off?
    raise 'Completed Campaign' if campaign.completed?

    campaign.completed!

    audience_label_ids = campaign.audience.select { |audience| audience['type'] == 'Label' }.pluck('id')
    audience_labels = campaign.account.labels.where(id: audience_label_ids).pluck(:title)
    process_audience(audience_labels)
  end

  private

  delegate :inbox, to: :campaign

  def process_audience(audience_labels)
    campaign.account.contacts.tagged_with(audience_labels, any: true).find_each do |contact|
      next if contact.email.blank?

      delivery = build_delivery(contact)
      content = Liquid::CampaignTemplateService.new(campaign: campaign, contact: contact).call(campaign.message)
      create_conversation_and_message(contact: contact, content: content, delivery: delivery)
    rescue StandardError => e
      delivery&.mark_failed!(e.message)
      Rails.logger.error("[Email Campaign #{campaign.id}] Failed to send to #{contact.email}: #{e.message}")
    end
  end

  def create_conversation_and_message(contact:, content:, delivery:)
    conversation = create_conversation(contact)
    message = create_message(contact: contact, conversation: conversation, content: content)
    delivery.update!(conversation: conversation, message: message)
  end

  def create_conversation(contact)
    Conversation.create!(
      account_id: campaign.account_id,
      inbox_id: inbox.id,
      contact_id: contact.id,
      contact_inbox_id: contact_inbox(contact).id,
      campaign_id: campaign.id,
      assignee_id: campaign.sender_id,
      additional_attributes: conversation_attributes
    )
  end

  def create_message(contact:, conversation:, content:)
    Messages::MessageBuilder.new(
      campaign.sender,
      conversation,
      message_params(contact, content)
    ).perform
  end

  def contact_inbox(contact)
    ContactInboxBuilder.new(contact: contact, inbox: inbox, source_id: contact.email).perform
  end

  def conversation_attributes
    { mail_subject: campaign.title, campaign_id: campaign.display_id }
  end

  def message_params(contact, content)
    ActionController::Parameters.new(content: content, campaign_id: campaign.id, to_emails: contact.email)
  end

  def build_delivery(contact)
    campaign.campaign_deliveries.find_or_create_by!(recipient: contact.email) do |delivery|
      delivery.account = campaign.account
      delivery.inbox = inbox
      delivery.contact = contact
    end
  end
end
