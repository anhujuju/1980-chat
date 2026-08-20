# frozen_string_literal: true

module ThreeCx
  class VoiceController < ActionController::API

    def call
      phone_number = "+#{params[:phone_number]}"
      channel = ::Channel::Voice.find_by(phone_number: phone_number)

      return head :not_found unless channel

      process_incoming_call(channel)
      
      render json: { status: 'ok' }
    rescue StandardError => e
      Rails.logger.error("3CX call webhook error: #{e.message}")
      Rails.logger.error(e.backtrace.join("\n"))
      head :internal_server_error
    end

    def status
      phone_number = "+#{params[:phone_number]}"
      channel = ::Channel::Voice.find_by(phone_number: phone_number)

      return head :not_found unless channel

      process_call_status(channel)
      
      render json: { status: 'ok' }
    rescue StandardError => e
      Rails.logger.error("3CX status webhook error: #{e.message}")
      Rails.logger.error(e.backtrace.join("\n"))
      head :internal_server_error
    end

    private

    def process_incoming_call(channel)
      call_params = params.permit(:CallId, :From, :To, :CallState, :Direction)
      
      # Create or find conversation
      contact_inbox = create_contact_and_inbox(channel, call_params[:From])
      conversation = create_conversation(contact_inbox, channel)
      
      # Create message for incoming call
      create_call_message(conversation, call_params)
      
      Rails.logger.info("3CX incoming call processed: #{call_params[:CallId]}")
    end

    def process_call_status(channel)
      status_params = params.permit(:CallId, :CallState, :Duration, :RecordingUrl)
      
      # Find conversation by call_id (stored in additional_attributes)
      conversation = find_conversation_by_call_id(channel, status_params[:CallId])
      
      return unless conversation

      update_call_status(conversation, status_params)
      
      Rails.logger.info("3CX call status updated: #{status_params[:CallId]} - #{status_params[:CallState]}")
    end

    def create_contact_and_inbox(channel, phone_number)
      contact = channel.inbox.account.contacts.find_or_create_by!(phone_number: phone_number) do |c|
        c.name = phone_number
      end

      ContactInbox.find_or_create_by!(
        contact: contact,
        inbox: channel.inbox,
        source_id: phone_number
      )
    end

    def create_conversation(contact_inbox, channel)
      Conversation.create!(
        account: channel.inbox.account,
        inbox: channel.inbox,
        contact: contact_inbox.contact,
        contact_inbox: contact_inbox,
        additional_attributes: {
          type: 'voice',
          provider: '3cx'
        }
      )
    end

    def create_call_message(conversation, call_params)
      conversation.messages.create!(
        account: conversation.account,
        inbox: conversation.inbox,
        message_type: :incoming,
        content: "Voice call from #{call_params[:From]}",
        content_type: 'voice_call',
        content_attributes: {
          call_id: call_params[:CallId],
          from: call_params[:From],
          to: call_params[:To],
          state: call_params[:CallState],
          direction: call_params[:Direction],
          provider: '3cx'
        }
      )
    end

    def find_conversation_by_call_id(channel, call_id)
      channel.inbox.conversations.joins(:messages).where(
        'messages.content_attributes @> ?', 
        { call_id: call_id }.to_json
      ).first
    end

    def update_call_status(conversation, status_params)
      message = conversation.messages.where(
        'content_attributes @> ?',
        { call_id: status_params[:CallId] }.to_json
      ).first

      return unless message

      message.content_attributes.merge!(
        state: status_params[:CallState],
        duration: status_params[:Duration],
        recording_url: status_params[:RecordingUrl]
      )
      message.save!
    end
  end
end
