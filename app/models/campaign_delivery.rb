# == Schema Information
#
# Table name: campaign_deliveries
#
#  id                  :bigint           not null, primary key
#  delivered_at        :datetime
#  error_code          :string
#  error_message       :text
#  failed_at           :datetime
#  last_response_at    :datetime
#  metadata            :jsonb            not null
#  read_at             :datetime
#  recipient           :string           not null
#  responded_at        :datetime
#  response_count      :integer          default(0), not null
#  sent_at             :datetime
#  status              :integer          default("pending"), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  account_id          :bigint           not null
#  campaign_id         :bigint           not null
#  contact_id          :bigint
#  conversation_id     :bigint
#  inbox_id            :bigint           not null
#  message_id          :bigint
#  provider_message_id :string
#
# Indexes
#
#  index_campaign_deliveries_on_account_id                 (account_id)
#  index_campaign_deliveries_on_account_id_and_sent_at     (account_id,sent_at)
#  index_campaign_deliveries_on_campaign_id                (campaign_id)
#  index_campaign_deliveries_on_campaign_id_and_recipient  (campaign_id,recipient) UNIQUE
#  index_campaign_deliveries_on_campaign_id_and_status     (campaign_id,status)
#  index_campaign_deliveries_on_contact_id                 (contact_id)
#  index_campaign_deliveries_on_conversation_id            (conversation_id)
#  index_campaign_deliveries_on_inbox_id                   (inbox_id)
#  index_campaign_deliveries_on_message_id                 (message_id)
#  index_campaign_deliveries_on_provider_message_id        (provider_message_id)
#  index_campaign_deliveries_on_responded_at               (responded_at)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (campaign_id => campaigns.id)
#  fk_rails_...  (contact_id => contacts.id) ON DELETE => nullify
#  fk_rails_...  (conversation_id => conversations.id) ON DELETE => nullify
#  fk_rails_...  (inbox_id => inboxes.id)
#  fk_rails_...  (message_id => messages.id) ON DELETE => nullify
#
class CampaignDelivery < ApplicationRecord
  belongs_to :account
  belongs_to :campaign
  belongs_to :inbox
  belongs_to :contact, optional: true
  belongs_to :conversation, optional: true
  belongs_to :message, optional: true

  enum status: { pending: 0, sent: 1, delivered: 2, read: 3, failed: 4, responded: 5 }

  validates :recipient, presence: true, uniqueness: { scope: :campaign_id }
  validates :response_count, numericality: { greater_than_or_equal_to: 0 }
  validate :associations_belong_to_campaign_account

  scope :between, lambda { |from, to|
    relation = all
    relation = relation.where('campaign_deliveries.created_at >= ?', from) if from.present?
    relation = relation.where('campaign_deliveries.created_at <= ?', to) if to.present?
    relation
  }

  def sync_from_message!(source_message)
    update!(message_association_attributes(source_message).merge(message_status_attributes(source_message)).compact)
  end

  def mark_sent!(provider_id: nil, at: Time.current)
    return if failed? || responded?

    update!(status: :sent, sent_at: sent_at || at, provider_message_id: provider_id.presence || provider_message_id)
  end

  def mark_failed!(error, code: nil, at: Time.current)
    update!(status: :failed, failed_at: at, error_code: code, error_message: error.to_s.first(2000))
  end

  def mark_responded!(at: Time.current)
    update!(
      status: :responded,
      responded_at: responded_at || at,
      last_response_at: at,
      response_count: response_count + 1
    )
  end

  def sync_from_whatsapp_status!(provider_status)
    timestamp = provider_status[:timestamp].present? ? Time.zone.at(provider_status[:timestamp].to_i) : Time.current

    case provider_status[:status]
    when 'failed' then sync_whatsapp_failure(provider_status, timestamp)
    when 'read' then sync_whatsapp_read(timestamp)
    when 'delivered' then sync_whatsapp_delivery(timestamp)
    when 'sent' then mark_sent!(at: timestamp)
    end
  end

  private

  def message_association_attributes(source_message)
    {
      message: source_message,
      conversation: source_message.conversation,
      contact: source_message.conversation&.contact,
      provider_message_id: source_message.source_id.presence || provider_message_id
    }
  end

  def message_status_attributes(source_message)
    case source_message.status
    when 'failed'
      { status: :failed, failed_at: source_message.updated_at, error_message: source_message.external_error }
    when 'read'
      message_read_attributes(source_message)
    when 'delivered'
      message_delivered_attributes(source_message)
    else
      failed? || responded? ? {} : { status: :sent, sent_at: sent_at || source_message.created_at }
    end
  end

  def message_read_attributes(source_message)
    {
      status: delivery_status(:read),
      sent_at: sent_at || source_message.created_at,
      delivered_at: delivered_at || source_message.updated_at,
      read_at: source_message.updated_at
    }
  end

  def message_delivered_attributes(source_message)
    {
      status: delivery_status(:delivered),
      sent_at: sent_at || source_message.created_at,
      delivered_at: source_message.updated_at
    }
  end

  def sync_whatsapp_failure(provider_status, timestamp)
    error = provider_status[:errors]&.first || {}
    error_message = [error[:code], error[:title]].compact_blank.join(': ').presence || 'WhatsApp delivery failed'
    mark_failed!(error_message, code: error[:code], at: timestamp)
  end

  def sync_whatsapp_read(timestamp)
    update!(
      status: delivery_status(:read),
      sent_at: sent_at || timestamp,
      delivered_at: delivered_at || timestamp,
      read_at: timestamp
    )
  end

  def sync_whatsapp_delivery(timestamp)
    update!(status: delivery_status(:delivered), sent_at: sent_at || timestamp, delivered_at: timestamp)
  end

  def delivery_status(next_status)
    responded? ? :responded : next_status
  end

  def associations_belong_to_campaign_account
    return if campaign.blank?

    errors.add(:account_id, 'must match the campaign account') if account_id != campaign.account_id
    errors.add(:inbox_id, 'must match the campaign inbox') if inbox_id != campaign.inbox_id
  end
end
