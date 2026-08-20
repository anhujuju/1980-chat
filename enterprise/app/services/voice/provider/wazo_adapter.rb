class Voice::Provider::WazoAdapter
  def initialize(channel)
    @channel = channel
  end

  def initiate_call(to:, _conference_sid: nil, _agent_id: nil)
    cfg = @channel.provider_config_hash

    # Preparar headers para autenticación con Wazo
    headers = {
      'Content-Type' => 'application/json',
      'X-Auth-Token' => get_auth_token(cfg)
    }

    # Parámetros de la llamada
    call_params = {
      source: {
        user: cfg['extension'] || cfg['user'],
        line_id: cfg['line_id']&.to_i
      },
      destination: {
        extension: format_destination_number(to),
        context: cfg['context'] || 'default'
      },
      variables: {
        CHATWOOT_CONVERSATION: "#{@channel.account_id}_#{Time.current.to_i}",
        CHATWOOT_INBOX: @channel.inbox.id.to_s,
        CHATWOOT_CHANNEL: @channel.id.to_s
      }
    }

    # Añadir webhook si está configurado
    if cfg['webhook_url'].present?
      call_params[:variables][:CHATWOOT_WEBHOOK] = cfg['webhook_url']
    end

    # Realizar la llamada a Wazo API
    response = make_wazo_request(
      cfg['api_url'],
      '/calls',
      headers,
      call_params
    )

    {
      call_sid: response['call_id'],
      wazo_call_id: response['call_id']
    }
  rescue StandardError => e
    Rails.logger.error("WAZO_CALL_ERROR: #{e.message}")
    Rails.logger.error(e.backtrace.join("\n"))
    raise "Error al iniciar llamada Wazo: #{e.message}"
  end

  private

  def get_auth_token(config)
    # Si ya tenemos un token válido, usarlo
    return config['auth_token'] if config['auth_token'].present? && !token_expired?(config)

    # Obtener nuevo token
    auth_response = RestClient.post(
      "#{config['api_url']}/auth",
      {
        backend: 'wazo_user',
        expiration: 3600
      }.to_json,
      {
        'Content-Type' => 'application/json',
        'Authorization' => "Basic #{Base64.strict_encode64("#{config['username']}:#{config['password']}")}"
      }
    )

    auth_data = JSON.parse(auth_response.body)
    
    # Actualizar token en la configuración
    config['auth_token'] = auth_data['data']['token']
    config['token_expires_at'] = Time.current.to_i + 3600
    
    auth_data['data']['token']
  rescue StandardError => e
    Rails.logger.error("WAZO_AUTH_ERROR: #{e.message}")
    raise "Error de autenticación con Wazo: #{e.message}"
  end

  def token_expired?(config)
    return true unless config['token_expires_at'].present?
    
    Time.current.to_i >= config['token_expires_at'].to_i - 300 # 5 min buffer
  end

  def format_destination_number(number)
    # Eliminar + y espacios
    clean_number = number.gsub(/[\s+]/, '')
    
    # Si el número es internacional, puede necesitar prefijo
    clean_number
  end

  def make_wazo_request(base_url, endpoint, headers, params)
    response = RestClient.post(
      "#{base_url}#{endpoint}",
      params.to_json,
      headers
    )
    
    JSON.parse(response.body)
  rescue RestClient::ExceptionWithResponse => e
    error_body = e.response.body rescue 'Sin detalles'
    Rails.logger.error("WAZO_API_ERROR: #{e.message} - #{error_body}")
    raise "Error en API de Wazo: #{e.message}"
  end
end
