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

      content = Liquid::CampaignTemplateService.new(campaign: campaign, contact: contact).call(campaign.message)
      create_conversation_and_message(contact: contact, content: content)
    rescue StandardError => e
      Rails.logger.error("[Email Campaign #{campaign.id}] Failed to send to #{contact.email}: #{e.message}")
    end
  end

  def create_conversation_and_message(contact:, content:)
    contact_inbox = ContactInboxBuilder.new(contact: contact, inbox: inbox, source_id: contact.email).perform
    conversation = Conversation.create!(
      account_id: campaign.account_id,
      inbox_id: inbox.id,
      contact_id: contact.id,
      contact_inbox_id: contact_inbox.id,
      campaign_id: campaign.id,
      assignee_id: campaign.sender_id,
      additional_attributes: {
        mail_subject: campaign.title,
        campaign_id: campaign.display_id
      }
    )

    Messages::MessageBuilder.new(
      campaign.sender,
      conversation,
      ActionController::Parameters.new(
        content: content,
        campaign_id: campaign.id,
        to_emails: contact.email
      )
    ).perform
  end
end
