require 'rails_helper'
describe CampaignListener do
  let(:listener) { described_class.instance }
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, identifier: '123') }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:campaign) { create(:campaign, inbox: inbox, account: account, trigger_rules: { url: 'https://test.com' }) }

  let!(:event) do
    Events::Base.new('campaign_triggered', Time.zone.now,
                     contact_inbox: contact_inbox, event_info: { campaign_id: campaign.display_id, custom_attributes: { order_id: 321 } })
  end

  describe '#campaign_triggered' do
    let(:builder) { double }

    before do
      allow(Campaigns::CampaignConversationBuilder).to receive(:new).and_return(builder)
      allow(builder).to receive(:perform)
    end

    context 'when params contain campaign id' do
      it 'triggers campaign conversation builder' do
        expect(Campaigns::CampaignConversationBuilder).to receive(:new)
          .with({ contact_inbox_id: contact_inbox.id, campaign_display_id: campaign.display_id, conversation_additional_attributes: {},
                  custom_attributes: { order_id: 321 } }).once
        listener.campaign_triggered(event)
      end
    end

    context 'when params does not contain campaign id' do
      it 'does not trigger campaign conversation builder' do
        event = Events::Base.new('campaign_triggered', Time.zone.now,
                                 contact_inbox: contact_inbox, event_info: {})
        expect(Campaigns::CampaignConversationBuilder).to receive(:new).exactly(0).times
        listener.campaign_triggered(event)
      end
    end
  end

  describe '#message_created' do
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

    it 'tracks outgoing messages linked to a campaign' do
      message = create(
        :message,
        account: account,
        inbox: inbox,
        conversation: conversation,
        message_type: :outgoing,
        additional_attributes: { campaign_id: campaign.id }
      )
      message_event = Events::Base.new('message_created', Time.zone.now, message: message)

      listener.message_created(message_event)

      delivery = campaign.campaign_deliveries.find_by!(message: message)
      expect(delivery).to be_sent
      expect(delivery.contact).to eq(contact)
    end

    it 'marks the latest campaign delivery as responded to an incoming message' do
      delivery = create(
        :campaign_delivery,
        campaign: campaign,
        account: account,
        inbox: inbox,
        contact: contact,
        conversation: conversation,
        status: :sent,
        sent_at: 5.minutes.ago
      )
      message = create(
        :message,
        account: account,
        inbox: inbox,
        conversation: conversation,
        message_type: :incoming,
        created_at: Time.current
      )
      message_event = Events::Base.new('message_created', Time.zone.now, message: message)

      listener.message_created(message_event)

      expect(delivery.reload).to be_responded
      expect(delivery.response_count).to eq(1)
    end
  end
end
