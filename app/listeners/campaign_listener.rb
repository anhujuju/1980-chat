class CampaignListener < BaseListener
  RESPONSE_WINDOW = 30.days

  def campaign_triggered(event)
    contact_inbox = event.data[:contact_inbox]
    campaign_display_id = event.data[:event_info][:campaign_id]
    custom_attributes = event.data[:event_info][:custom_attributes]

    return if campaign_display_id.blank?

    ::Campaigns::CampaignConversationBuilder.new(
      contact_inbox_id: contact_inbox.id,
      campaign_display_id: campaign_display_id,
      conversation_additional_attributes: event.data[:event_info].except(:campaign_id, :custom_attributes),
      custom_attributes: custom_attributes
    ).perform
  end

  def message_created(event)
    message = event.data[:message]

    if message.outgoing?
      track_outgoing_message(message)
    elsif message.incoming?
      track_campaign_response(message)
    end
  end

  def message_updated(event)
    message = event.data[:message]
    track_outgoing_message(message) if message.outgoing?
  end

  private

  def track_outgoing_message(message)
    campaign_id = message.additional_attributes['campaign_id']
    return if campaign_id.blank?

    campaign = message.account.campaigns.find_by(id: campaign_id)
    return if campaign.blank?

    delivery = campaign.campaign_deliveries.find_or_initialize_by(recipient: recipient_for(message))
    delivery.assign_attributes(
      account: message.account,
      inbox: campaign.inbox,
      contact: message.conversation&.contact,
      conversation: message.conversation,
      message: message
    )
    delivery.save!
    delivery.sync_from_message!(message)
  end

  def track_campaign_response(message)
    delivery = exact_campaign_delivery(message) || recent_campaign_delivery(message)
    return if delivery.blank?

    delivery.mark_responded!(at: message.created_at)
  end

  def exact_campaign_delivery(message)
    campaign_id = message.conversation&.campaign_id
    return if campaign_id.blank?

    CampaignDelivery.find_by(
      campaign_id: campaign_id,
      contact_id: message.conversation.contact_id,
      inbox_id: message.inbox_id
    )
  end

  def recent_campaign_delivery(message)
    message.account.campaign_deliveries
           .where(contact_id: message.conversation&.contact_id, inbox_id: message.inbox_id, failed_at: nil, responded_at: nil)
           .where(sent_at: (message.created_at - RESPONSE_WINDOW)..message.created_at)
           .order(sent_at: :desc)
           .first
  end

  def recipient_for(message)
    contact = message.conversation&.contact
    candidates = [contact&.phone_number, contact&.email, message.conversation&.contact_inbox&.source_id]
    candidates.filter_map(&:presence).first || "message:#{message.id}"
  end
end
