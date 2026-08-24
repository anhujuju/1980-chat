class Campaigns::DeliveryBackfillService
  pattr_initialize [:account!, :campaigns!]

  def perform
    return if campaigns.none?

    Message.unscoped
           .where(account_id: account.id)
           .where("messages.additional_attributes ? 'campaign_id'")
           .where("messages.additional_attributes ->> 'campaign_id' IN (?)", campaigns.pluck(:id).map(&:to_s))
           .includes(conversation: :contact)
           .find_each { |message| backfill_message(message) }
  end

  private

  def backfill_message(message)
    campaign_id = message.additional_attributes['campaign_id'].to_i
    campaign = campaigns_by_id[campaign_id]
    return if campaign.blank? || !message.outgoing?

    delivery = campaign.campaign_deliveries.find_or_initialize_by(recipient: recipient_for(message))
    delivery.assign_attributes(
      account: account,
      inbox: campaign.inbox,
      contact: message.conversation&.contact,
      conversation: message.conversation,
      message: message
    )
    delivery.save!
    delivery.sync_from_message!(message)
    backfill_response(delivery)
  end

  def backfill_response(delivery)
    return if delivery.responded_at.present? || delivery.conversation.blank?

    responses = delivery.conversation.messages.incoming
                        .where('created_at > ?', delivery.sent_at || delivery.created_at)
                        .order(:created_at)
    return if responses.none?

    first_response = responses.first
    delivery.update!(
      status: :responded,
      responded_at: first_response.created_at,
      last_response_at: responses.last.created_at,
      response_count: responses.count
    )
  end

  def recipient_for(message)
    contact = message.conversation&.contact
    candidates = [contact&.phone_number, contact&.email, message.conversation&.contact_inbox&.source_id]
    candidates.filter_map(&:presence).first || "message:#{message.id}"
  end

  def campaigns_by_id
    @campaigns_by_id ||= campaigns.index_by(&:id)
  end
end
