class Voice::Provider::SipGenericAdapter
  def initialize(channel)
    @channel = channel
  end

  def initiate_call(to:, _conference_sid: nil, _agent_id: nil)
    cfg = @channel.provider_config_hash

    # Para SIP genérico, el WebPhone maneja las llamadas en el frontend
    # Este método solo registra la intención y retorna configuración para el cliente
    Rails.logger.info("SIP_GENERIC_CALL_INITIATED: to=#{to}, channel=#{@channel.id}")
    
    {
      provider: 'sip_generic',
      destination: format_destination_number(to),
      config: {
        websocket_server: cfg['websocket_server'],
        sip_uri: cfg['sip_uri'],
        display_name: cfg['display_name'] || 'Chatwoot Agent'
      },
      message: 'Call will be initiated by WebPhone'
    }
  rescue StandardError => e
    Rails.logger.error("SIP_GENERIC_CALL_ERROR: #{e.message}")
    Rails.logger.error(e.backtrace.join("\n"))
    raise "Error al iniciar llamada SIP: #{e.message}"
  end

  private

  def format_destination_number(number)
    # Limpiar número
    clean_number = number.gsub(/[\s+]/, '')
    
    # Si ya es un SIP URI, devolverlo tal cual
    return clean_number if clean_number.start_with?('sip:')
    
    # Si es solo un número, intentar formatearlo como SIP URI si hay un dominio configurado
    cfg = @channel.provider_config_hash
    if cfg['sip_uri'].present? && cfg['sip_uri'] =~ /sip:.+@(.+)/
      domain = Regexp.last_match(1)
      return "sip:#{clean_number}@#{domain}"
    end
    
    clean_number
  end
end
