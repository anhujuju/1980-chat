class Webhooks::WhatsappEventsJob < ApplicationJob
  queue_as :default

  def perform(params = {})
    params = params.deep_symbolize_keys
    channel = find_channel_from_whatsapp_business_payload(params)
    Rails.logger.info("[WHATSAPP] Processing webhook for #{params[:phone_number]} channel=#{channel&.id} provider=#{channel&.provider}")

    if channel_is_inactive?(channel)
      Rails.logger.warn("Inactive WhatsApp channel: #{channel&.phone_number || "unknown - #{params[:phone_number]}"}")
      return
    end

    case channel.provider
    when 'whatsapp_cloud'
      Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: channel.inbox, params: params).perform
    when 'gupshup'
      Whatsapp::IncomingMessageGupshupService.new(inbox: channel.inbox, params: params).perform
    else
      Whatsapp::IncomingMessageService.new(inbox: channel.inbox, params: params).perform
    end
  end

  private

  def channel_is_inactive?(channel)
    return true if channel.blank?
    return true unless channel.account.active?

    # Incoming Meta webhooks are already matched by phone_number_id in get_channel_from_wb_payload.
    # Do not drop inbound messages/media just because the outbound Graph token needs reauthorization.
    return false if channel.whatsapp_cloud?

    # Gupshup uses static API keys (not OAuth), so reauthorization_required
    # doesn't mean the auth is invalid. Only block non-Gupshup channels.
    return true if channel.reauthorization_required? && !channel.gupshup?

    false
  end

  def valid_whatsapp_cloud_channel?(channel)
    return false unless channel.whatsapp_cloud?

    health_status = Whatsapp::HealthService.new(channel).fetch_health_status
    channel.reauthorized! if health_status.present?
    health_status.present?
  rescue StandardError => e
    Rails.logger.warn("[WHATSAPP] Channel health check failed for #{channel.phone_number}: #{e.message}")
    false
  end

  def find_channel_by_url_param(params)
    return unless params[:phone_number]

    Channel::Whatsapp.find_by(phone_number: params[:phone_number])
  end

  def find_channel_from_whatsapp_business_payload(params)
    # Gupshup V3 sends gs_app_id alongside object: whatsapp_business_account
    return get_channel_from_gupshup_payload(params) if params[:object] == 'whatsapp_business_account' && params[:gs_app_id].present?

    # for the case where facebook cloud api support multiple numbers for a single app
    # https://github.com/chatwoot/chatwoot/issues/4712#issuecomment-1173838350
    return get_channel_from_wb_payload(params) if params[:object] == 'whatsapp_business_account'

    find_channel_by_url_param(params)
  end

  def get_channel_from_gupshup_payload(wb_params)
    gs_app_id = wb_params[:gs_app_id]
    phone_number = "+#{wb_params[:entry].first[:changes].first.dig(:value, :metadata, :display_phone_number)}"

    Channel::Whatsapp.find_by(provider: 'gupshup', phone_number: phone_number) ||
      Channel::Whatsapp.where(provider: 'gupshup').find { |ch| ch.provider_config['app_id'] == gs_app_id }
  end

  def get_channel_from_wb_payload(wb_params)
    phone_number = "+#{wb_params[:entry].first[:changes].first.dig(:value, :metadata, :display_phone_number)}"
    phone_number_id = wb_params[:entry].first[:changes].first.dig(:value, :metadata, :phone_number_id)
    channel = Channel::Whatsapp.find_by(phone_number: phone_number)
    # validate to ensure the phone number id matches the whatsapp channel
    return channel if channel && channel.provider_config['phone_number_id'] == phone_number_id
  end
end
