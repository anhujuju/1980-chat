class Api::V1::Accounts::VoiceSipSessionsController < Api::V1::Accounts::BaseController
  STALE_AFTER = 90.seconds
  CACHE_EXPIRY = 2.minutes
  DEFAULT_SIP_WEBSOCKET_SERVER = 'wss://demo.1980tic.cloud:443/ws'
  DEFAULT_SIP_DOMAIN = 'demo.1980tic.cloud'

  before_action :set_device_id, only: [:create, :update, :destroy]

  def show
    session = active_session
    sip_config_response = persisted_sip_config_response
    return render json: { active: false }.merge(sip_config_response) unless session

    render json: {
      active: true,
      active_session: public_session(session),
      current_device: current_device?(session),
    }.merge(sip_config_response)
  end

  def sip_config
    render json: persisted_sip_config_response
  end

  def update_sip_config
    account_user.update!(sip_config: normalized_sip_config)

    render json: persisted_sip_config_response
  end

  def destroy_sip_config
    account_user.update!(sip_config: {})

    render json: { configured: false, sip_config: {} }
  end

  def create
    session = active_session

    if session && !current_device?(session) && !force_takeover?
      return render json: { error: 'active_elsewhere', active_session: public_session(session) }, status: :conflict
    end

    write_session!
    render json: { active: true, current_device: true, active_session: public_session(read_session) }
  end

  def update
    session = active_session

    if session && !current_device?(session)
      return render json: { error: 'active_elsewhere', active_session: public_session(session) }, status: :conflict
    end

    return render json: { active: false }, status: :not_found unless session

    write_session!(session)
    render json: { active: true, current_device: true, active_session: public_session(read_session) }
  end

  def destroy
    session = read_session
    Rails.cache.delete(cache_key) if session.blank? || current_device?(session) || force_takeover?

    render json: { success: true }
  end

  def call_log
    unless voice_inbox_available?
      Rails.logger.warn(
        "[VOICE SIP] Call log skipped: voice inbox missing for account #{Current.account.id}, user #{Current.user.id}"
      )

      return render json: {
        success: false,
        skipped: true,
        reason: 'voice_inbox_missing'
      }
    end

    conversation = resolve_call_conversation!
    message = Voice::CallMessageBuilder.perform!(
      conversation: conversation,
      direction: call_direction,
      payload: call_payload,
      user: call_direction == 'outbound' ? Current.user : nil,
      timestamps: call_timestamps
    )
    update_conversation_call_state!(conversation)

    render json: {
      success: true,
      conversation_id: conversation.display_id,
      message_id: message.id
    }
  end

  private

  def cache_key
    "voice_sip_session:#{Current.account.id}:#{Current.user.id}"
  end

  def account_user
    @account_user ||= Current.account.account_users.find_by!(user_id: Current.user.id)
  end

  def persisted_sip_config
    account_user.sip_config || {}
  end

  def persisted_sip_config_response
    config = persisted_sip_config
    configured = config['extension'].present? && config['password'].present?
    { configured: configured, sip_config: configured ? config : {} }
  end

  def normalized_sip_config
    config = params.require(:sip_config).permit(
      :websocket_server,
      :domain,
      :extension,
      :password,
      :display_name
    ).to_h

    {
      websocket_server: config['websocket_server'].presence || DEFAULT_SIP_WEBSOCKET_SERVER,
      domain: config['domain'].presence || DEFAULT_SIP_DOMAIN,
      extension: config['extension'].to_s.strip,
      password: config['password'].to_s,
      display_name: config['display_name'].presence || Current.user.name
    }.compact
  end

  def read_session
    Rails.cache.read(cache_key)
  end

  def active_session
    session = read_session
    return if session.blank?

    last_seen_at = Time.zone.parse(session[:last_seen_at].to_s)
    return session if last_seen_at && last_seen_at >= STALE_AFTER.ago

    Rails.cache.delete(cache_key)
    nil
  rescue ArgumentError, TypeError
    Rails.cache.delete(cache_key)
    nil
  end

  def write_session!(existing = {})
    Rails.cache.write(
      cache_key,
      {
        account_id: Current.account.id,
        user_id: Current.user.id,
        device_id: @device_id,
        device_name: params[:device_name].presence || existing[:device_name] || 'Dispositivo',
        extension: params[:extension].presence || existing[:extension],
        last_seen_at: Time.zone.now.iso8601
      },
      expires_in: CACHE_EXPIRY
    )
  end

  def public_session(session)
    session.slice(:device_id, :device_name, :extension, :last_seen_at)
  end

  def current_device?(session)
    session[:device_id].present? && session[:device_id] == @device_id
  end

  def force_takeover?
    ActiveModel::Type::Boolean.new.cast(params[:force])
  end

  def set_device_id
    @device_id = params[:device_id].to_s
    render json: { error: 'device_id_required' }, status: :unprocessable_entity if @device_id.blank?
  end

  def resolve_call_conversation!
    selected_conversation || latest_voice_conversation || create_voice_conversation!
  end

  def selected_conversation
    conversation_id = params[:conversation_id].presence
    return if conversation_id.blank?

    conversation = Current.account.conversations.find_by(display_id: conversation_id) ||
      Current.account.conversations.find_by(id: conversation_id)
    return conversation if conversation&.inbox&.channel_type == 'Channel::Voice'
  end

  def latest_voice_conversation
    call_contact_inbox.conversations
                      .where(inbox_id: voice_inbox.id, account_id: Current.account.id)
                      .order(last_activity_at: :desc)
                      .first
  end

  def create_voice_conversation!
    Current.account.conversations.create!(
      inbox: voice_inbox,
      contact: call_contact,
      contact_inbox: call_contact_inbox,
      status: :open,
      additional_attributes: {
        'type' => 'voice',
        'provider' => 'sip_generic',
        'extension' => params[:extension]
      }.compact
    )
  end

  def voice_inbox
    @voice_inbox ||= find_voice_inbox
    raise ActiveRecord::RecordNotFound, 'Voice inbox not found' if @voice_inbox.blank?

    @voice_inbox
  end

  def voice_inbox_available?
    find_voice_inbox.present?
  end

  def find_voice_inbox
    Current.user.assigned_inboxes
                .where(account_id: Current.account.id, channel_type: 'Channel::Voice')
                .first ||
      Current.account.inboxes.where(channel_type: 'Channel::Voice').first
  end

  def call_contact_inbox
    @call_contact_inbox ||= ContactInbox.find_or_create_by!(
      contact: call_contact,
      inbox: voice_inbox
    ) do |contact_inbox|
      contact_inbox.source_id = call_source_id
    end
  end

  def call_contact
    @call_contact ||= begin
      contact = call_phone_number.present? ? Current.account.contacts.find_by(phone_number: call_phone_number) : nil
      contact ||= Current.account.contacts.find_by(identifier: call_identifier)
      contact || create_call_contact!
    end
  end

  def create_call_contact!
    attrs = {
      name: call_source_id,
      identifier: call_identifier
    }
    attrs[:phone_number] = call_phone_number if call_phone_number.present?
    Current.account.contacts.create!(attrs)
  rescue ActiveRecord::RecordInvalid
    Current.account.contacts.create!(
      name: call_source_id,
      identifier: "#{call_identifier}:#{SecureRandom.hex(4)}"
    )
  end

  def call_phone_number
    @call_phone_number ||= begin
      number = call_source_id
      return nil unless number.start_with?('+')

      Phonelib.valid?(number) ? number : nil
    rescue NameError
      number
    end
  end

  def call_identifier
    @call_identifier ||= "sip:#{call_source_id}"
  end

  def call_source_id
    @call_source_id ||= begin
      raw_number = params[:remote_number].presence || params[:phone_number].presence || 'unknown'
      raw_number.to_s.sub(/\Asip:/, '').split('@').first
    end
  end

  def call_direction
    @call_direction ||= params[:direction].to_s == 'incoming' ? 'incoming' : 'outbound'
  end

  def call_payload
    {
      call_sid: params[:call_sid].presence || SecureRandom.uuid,
      status: params[:status].presence || 'completed',
      call_direction: call_direction,
      duration: params[:duration],
      call_duration: params[:duration],
      call_started_at: params[:started_at],
      call_ended_at: params[:ended_at],
      from_number: from_number,
      to_number: to_number,
      provider: 'sip_generic',
      extension: params[:extension]
    }.compact
  end

  def call_timestamps
    {
      created_at: parse_timestamp(params[:started_at])&.to_i || Time.zone.now.to_i,
      ringing_at: parse_timestamp(params[:ringing_at])&.to_i || Time.zone.now.to_i
    }
  end

  def update_conversation_call_state!(conversation)
    conversation.update!(
      identifier: call_payload[:call_sid],
      additional_attributes: conversation.additional_attributes.merge(
        'call_direction' => call_direction,
        'call_status' => call_payload[:status],
        'call_duration' => call_payload[:duration],
        'call_started_at' => call_payload[:call_started_at],
        'call_ended_at' => call_payload[:call_ended_at],
        'agent_id' => Current.user.id,
        'provider' => 'sip_generic',
        'extension' => params[:extension]
      ).compact,
      last_activity_at: Time.zone.now
    )
  end

  def from_number
    call_direction == 'outbound' ? params[:extension] : call_source_id
  end

  def to_number
    call_direction == 'outbound' ? call_source_id : params[:extension]
  end

  def parse_timestamp(value)
    Time.zone.parse(value.to_s) if value.present?
  rescue ArgumentError, TypeError
    nil
  end
end
