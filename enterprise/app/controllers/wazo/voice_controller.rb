class Wazo::VoiceController < ActionController::API

  def call
    # Webhook de llamada de Wazo
    handle_call_event
    head :ok
  rescue StandardError => e
    Rails.logger.error("WAZO_CALL_WEBHOOK_ERROR: #{e.message}")
    Rails.logger.error(e.backtrace.join("\n"))
    head :bad_request
  end

  def status
    # Webhook de estado de llamada de Wazo
    handle_status_event
    head :ok
  rescue StandardError => e
    Rails.logger.error("WAZO_STATUS_WEBHOOK_ERROR: #{e.message}")
    Rails.logger.error(e.backtrace.join("\n"))
    head :bad_request
  end

  private

  def handle_call_event
    phone_number = "+#{params[:phone_number]}"
    channel = find_channel(phone_number)
    
    return unless channel

    call_data = extract_call_data

    # Determinar si es llamada entrante o saliente
    if call_data[:direction] == 'incoming'
      process_inbound_call(channel, call_data)
    else
      process_outbound_call(channel, call_data)
    end
  end

  def handle_status_event
    phone_number = "+#{params[:phone_number]}"
    channel = find_channel(phone_number)
    
    return unless channel

    call_sid = params[:call_id] || params[:CallSid]
    status = map_wazo_status(params[:status] || params[:event])

    # Actualizar estado de la llamada
    Voice::StatusUpdateService.new(
      account: channel.account,
      call_sid: call_sid,
      call_status: status,
      payload: params.to_unsafe_h
    ).perform
  end

  def process_inbound_call(channel, call_data)
    Voice::InboundCallBuilder.perform!(
      account: channel.account,
      inbox: channel.inbox,
      from_number: call_data[:from],
      call_sid: call_data[:call_id]
    )
  end

  def process_outbound_call(channel, call_data)
    # La llamada saliente ya fue creada por OutboundCallBuilder
    # Aquí solo actualizamos el estado si es necesario
    Rails.logger.info("WAZO_OUTBOUND_CALL: #{call_data[:call_id]}")
  end

  def extract_call_data
    {
      call_id: params[:call_id] || params[:CallSid],
      from: normalize_number(params[:from] || params[:From]),
      to: normalize_number(params[:to] || params[:To]),
      direction: params[:direction] || detect_direction,
      status: params[:status] || params[:CallStatus],
      event: params[:event]
    }
  end

  def detect_direction
    # Si el número origen es el de nuestro inbox, es saliente
    phone_number = "+#{params[:phone_number]}"
    from_number = normalize_number(params[:from] || params[:From])
    
    from_number == phone_number ? 'outbound' : 'incoming'
  end

  def normalize_number(number)
    return nil unless number.present?
    
    # Asegurar formato E.164
    clean = number.gsub(/[^0-9+]/, '')
    clean.start_with?('+') ? clean : "+#{clean}"
  end

  def map_wazo_status(wazo_status)
    # Mapear estados de Wazo a estados de Chatwoot
    case wazo_status&.downcase
    when 'ringing', 'ring'
      'ringing'
    when 'answered', 'up', 'in-progress'
      'in-progress'
    when 'completed', 'hangup'
      'completed'
    when 'no-answer', 'noanswer'
      'no-answer'
    when 'busy', 'failed', 'cancel'
      'failed'
    else
      wazo_status
    end
  end

  def find_channel(phone_number)
    Channel::Voice.find_by(
      phone_number: phone_number,
      provider: 'wazo'
    )
  end
end
