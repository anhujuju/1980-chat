require 'rails_helper'

RSpec.describe Campaigns::AnalyticsService do
  let(:account) { create(:account) }
  let(:campaign) { create(:campaign, account: account) }

  before do
    allow(Campaigns::DeliveryBackfillService).to receive(:new).and_call_original
  end

  it 'returns cumulative campaign metrics and response rates' do
    create(:campaign_delivery, campaign: campaign, sent_at: 5.minutes.ago, delivered_at: 4.minutes.ago, read_at: 3.minutes.ago)
    create(:campaign_delivery, campaign: campaign, sent_at: 5.minutes.ago, delivered_at: 4.minutes.ago,
                               responded_at: 2.minutes.ago, status: :responded)
    create(:campaign_delivery, campaign: campaign, failed_at: 2.minutes.ago, status: :failed)

    result = described_class.new(account: account).perform

    expect(result[:summary]).to include(
      recipients: 3,
      sent: 2,
      delivered: 2,
      read: 1,
      responded: 1,
      ignored: 1,
      failed: 1,
      response_rate: 50.0
    )
    expect(result[:campaigns].first[:title]).to eq(campaign.title)
  end

  it 'filters scheduled campaigns by their scheduled date' do
    email_inbox = create(:inbox, account: account, channel: create(:channel_email, account: account))
    scheduled_campaign = create(:campaign, account: account, inbox: email_inbox)
    scheduled_campaign.update!(created_at: 2.weeks.ago, scheduled_at: 2.days.ago)
    create(:campaign_delivery, campaign: scheduled_campaign, sent_at: 2.days.ago)

    result = described_class.new(account: account, from: 3.days.ago.to_date.to_s, to: Date.current.to_s).perform

    expect(result[:campaigns].pluck(:id)).to contain_exactly(scheduled_campaign.display_id)
    expect(result[:summary][:recipients]).to eq(1)
  end
end
