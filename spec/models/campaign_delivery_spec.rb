require 'rails_helper'

RSpec.describe CampaignDelivery do
  describe '#sync_from_whatsapp_status!' do
    let(:delivery) { create(:campaign_delivery, provider_message_id: 'wamid.123', sent_at: 2.minutes.ago) }

    it 'records cumulative delivery and read timestamps' do
      delivery.sync_from_whatsapp_status!(status: 'delivered', timestamp: 1.minute.ago.to_i)
      delivery.sync_from_whatsapp_status!(status: 'read', timestamp: Time.current.to_i)

      expect(delivery.reload).to be_read
      expect(delivery.delivered_at).to be_present
      expect(delivery.read_at).to be_present
    end

    it 'records provider failures' do
      delivery.sync_from_whatsapp_status!(
        status: 'failed',
        timestamp: Time.current.to_i,
        errors: [{ code: 13_100, title: 'Message failed' }]
      )

      expect(delivery.reload).to be_failed
      expect(delivery.error_code).to eq('13100')
      expect(delivery.error_message).to include('Message failed')
    end

    it 'keeps the response state when a late read receipt arrives' do
      delivery.update!(status: :responded, responded_at: 1.minute.ago, response_count: 1)

      delivery.sync_from_whatsapp_status!(status: 'read', timestamp: Time.current.to_i)

      expect(delivery.reload).to be_responded
      expect(delivery.read_at).to be_present
      expect(delivery.response_count).to eq(1)
    end
  end

  describe '#mark_responded!' do
    it 'keeps the first response and counts subsequent replies' do
      delivery = create(:campaign_delivery, status: :sent, sent_at: 2.minutes.ago)
      first_response_at = 1.minute.ago

      delivery.mark_responded!(at: first_response_at)
      delivery.mark_responded!(at: Time.current)

      expect(delivery.reload.response_count).to eq(2)
      expect(delivery.responded_at.to_i).to eq(first_response_at.to_i)
      expect(delivery.last_response_at).to be > first_response_at
    end
  end
end
