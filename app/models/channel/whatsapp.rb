# == Schema Information
#
# Table name: channel_whatsapp
#
#  id                             :bigint           not null, primary key
#  message_templates              :jsonb
#  message_templates_last_updated :datetime
#  phone_number                   :string           not null
#  provider                       :string           default("default")
#  provider_config                :jsonb
#  created_at                     :datetime         not null
#  updated_at                     :datetime         not null
#  account_id                     :integer          not null
#
# Indexes
#
#  index_channel_whatsapp_on_phone_number  (phone_number) UNIQUE
#

class Channel::Whatsapp < ApplicationRecord
  include Channelable
  include Reauthorizable

  self.table_name = 'channel_whatsapp'
  EDITABLE_ATTRS = [:phone_number, :provider, { provider_config: {} }].freeze

  # default at the moment is 360dialog lets change later.
  PROVIDERS = %w[default whatsapp_cloud gupshup].freeze
  before_validation :ensure_webhook_verify_token

  validates :provider, inclusion: { in: PROVIDERS }
  validates :phone_number, presence: true, uniqueness: true
  validate :validate_provider_config

  after_create :sync_templates, :setup_webhooks
  before_destroy :teardown_webhooks

  def name
    'Whatsapp'
  end

  def whatsapp?
    true
  end

  def whatsapp_cloud?
    provider == 'whatsapp_cloud'
  end

  def gupshup?
    provider == 'gupshup'
  end

  def provider_service
    case provider
    when 'whatsapp_cloud'
      Whatsapp::Providers::WhatsappCloudService.new(whatsapp_channel: self)
    when 'gupshup'
      Whatsapp::Providers::WhatsappGupshupService.new(whatsapp_channel: self)
    else
      Whatsapp::Providers::Whatsapp360DialogService.new(whatsapp_channel: self)
    end
  end

  def mark_message_templates_updated
    # rubocop:disable Rails/SkipsModelValidations
    update_column(:message_templates_last_updated, Time.zone.now)
    # rubocop:enable Rails/SkipsModelValidations
  end

  delegate :send_message, to: :provider_service
  delegate :send_template, to: :provider_service
  delegate :sync_templates, to: :provider_service
  delegate :media_url, to: :provider_service
  delegate :api_headers, to: :provider_service

  def setup_webhooks
    perform_webhook_setup
  rescue StandardError => e
    Rails.logger.error "[WHATSAPP] Webhook setup failed: #{e.message}"
    # Don't immediately prompt reauthorization — webhook setup can fail
    # for transient reasons (network, rate limits). The channel is still
    # usable for outgoing messages; only prompt reauth on auth errors.
    if e.message.include?('401') || e.message.include?('Unauthorized') || e.message.include?('Invalid Credentials')
      prompt_reauthorization!
    end
  end

  private

  def ensure_webhook_verify_token
    provider_config['webhook_verify_token'] ||= SecureRandom.hex(16) if %w[whatsapp_cloud gupshup].include?(provider)
  end

  def validate_provider_config
    errors.add(:provider_config, 'Invalid Credentials') unless provider_service.validate_provider_config?
  end

  def perform_webhook_setup
    case provider
    when 'whatsapp_cloud'
      business_account_id = provider_config['business_account_id']
      api_key = provider_config['api_key']

      Whatsapp::WebhookSetupService.new(self, business_account_id, api_key).perform
    when 'gupshup'
      Whatsapp::GupshupWebhookSetupService.new(self).perform
    end
  end

  def teardown_webhooks
    case provider
    when 'whatsapp_cloud'
      Whatsapp::WebhookTeardownService.new(self).perform
    when 'gupshup'
      Whatsapp::GupshupWebhookTeardownService.new(self).perform
    end
  end
end
