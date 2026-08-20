# == Schema Information
#
# Table name: channel_voice
#
#  id                    :bigint           not null, primary key
#  additional_attributes :jsonb
#  phone_number          :string
#  provider              :string           default("twilio"), not null
#  provider_config       :jsonb            not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  account_id            :integer          not null
#
# Indexes
#
#  index_channel_voice_on_account_id    (account_id)
#  index_channel_voice_on_phone_number  (phone_number) UNIQUE WHERE (phone_number IS NOT NULL)
#

class Channel::Voice < ApplicationRecord
  include Channelable

  self.table_name = 'channel_voice'

  belongs_to :account

  # Validaciones condicionales
  validates :phone_number, presence: true, if: :requires_phone_number?
  validates :phone_number, phone: { possible: true, types: %i[voip mobile fixed_line] }, allow_blank: true
  validates :provider, presence: true, inclusion: { in: %w[twilio wazo 3cx sip_generic] }
  validates :provider_config, presence: true

  # Validaciones específicas por provider
  validate :validate_provider_config

  def name
    if provider == 'sip_generic'
      "SIP: #{provider_config['username']}@#{provider_config['domain']}"
    else
      "Voice (#{phone_number})"
    end
  end

  def messaging_window_enabled?
    false
  end

  private

  def requires_phone_number?
    # Solo requerir phone_number para providers tradicionales, NO para SIP Generic
    provider != 'sip_generic'
  end

  def validate_provider_config
    case provider
    when 'twilio'
      validate_twilio_config
    when 'wazo'
      validate_wazo_config
    when '3cx'
      validate_3cx_config
    when 'sip_generic'
      validate_sip_generic_config
    end
  end

  def validate_twilio_config
    required_keys = %w[account_sid auth_token api_key_sid api_key_secret]
    missing_keys = required_keys - provider_config.keys

    return if missing_keys.empty?

    errors.add(:provider_config, "missing required keys: #{missing_keys.join(', ')}")
  end

  def validate_wazo_config
    required_keys = %w[api_url username password]
    missing_keys = required_keys - provider_config.keys

    return if missing_keys.empty?

    errors.add(:provider_config, "missing required keys: #{missing_keys.join(', ')}")
  end

  def validate_3cx_config
    required_keys = %w[api_url username api_key extension]
    missing_keys = required_keys - provider_config.keys

    return if missing_keys.empty?

    errors.add(:provider_config, "missing required keys: #{missing_keys.join(', ')}")
  end

  def validate_sip_generic_config
    # SIP Generic requiere domain, username, password, websocket_server
    required_keys = %w[domain username password websocket_server]
    missing_keys = required_keys - provider_config.keys

    return if missing_keys.empty?

    errors.add(:provider_config, "missing required keys: #{missing_keys.join(', ')}")
  end
end
