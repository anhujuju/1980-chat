# frozen_string_literal: true

FactoryBot.define do
  factory :campaign_delivery do
    campaign
    account { campaign.account }
    inbox { campaign.inbox }
    sequence(:recipient) { |number| "+57300000#{number.to_s.rjust(4, '0')}" }
    status { :pending }
  end
end
