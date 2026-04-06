class Api::V1::Accounts::VoiceConfigsController < Api::V1::Accounts::BaseController
  before_action :check_authorization

  def show
    # Buscar el primer Voice Inbox configurado para esta cuenta
    voice_inbox = Current.account.inboxes.where(channel_type: 'Channel::Voice').first

    if voice_inbox.blank?
      head :not_found
      return
    end

    # Obtener configuración del provider
    channel = voice_inbox.channel
    config = channel.provider_config

    render json: {
      ws_server: config['ws_server'],
      domain: config['domain'],
      username: config['username'],
      password: config['password']
    }
  end

  private

  def check_authorization
    authorize(Current.account, :show?)
  end
end
