class Api::V1::Accounts::VoiceConfigController < Api::V1::Accounts::BaseController
  before_action :check_authorization

  def show
    # Buscar el canal de voz configurado para esta cuenta
    voice_channel = Current.account.inboxes
                           .joins("INNER JOIN channel_voice ON channel_voice.id = inboxes.channel_id")
                           .where(inboxes: { channel_type: 'Channel::Voice' })
                           .first&.channel

    if voice_channel.blank?
      render json: { error: 'No voice channel configured' }, status: :not_found
      return
    end

    config = voice_channel.provider_config

    # Solo exponer datos seguros para el frontend
    safe_config = {
      provider: voice_channel.provider,
      phone_number: voice_channel.phone_number
    }

    # Para sip_generic, incluir credenciales necesarias para JsSIP
    if voice_channel.provider == 'sip_generic'
      safe_config[:provider_config] = {
        websocket_server: config['websocket_server'],
        sip_uri: config['sip_uri'],
        password: config['password'],
        display_name: config['display_name']
      }
    end

    render json: safe_config
  end
end