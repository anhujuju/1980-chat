namespace :chatwoot do
  namespace :gupshup do
    desc 'Clear reauthorization flag for Gupshup WhatsApp channels'
    task reauthorize: :environment do
      channels = Channel::Whatsapp.where(provider: 'gupshup')
      if channels.empty?
        puts 'No Gupshup channels found.'
        next
      end

      channels.each do |channel|
        was_required = channel.reauthorization_required?
        channel.reauthorized! if was_required
        puts "Channel #{channel.phone_number} (id=#{channel.id}): " \
             "#{was_required ? 'was reauthorization_required, NOW CLEARED' : 'was OK, no action needed'}"
      end

      # Also retry webhook setup for each channel
      channels.each do |channel|
        puts "Retrying webhook setup for #{channel.phone_number}..."
        begin
          result = Whatsapp::GupshupWebhookSetupService.new(channel).perform
          puts "  Webhook setup result: #{result}"
        rescue StandardError => e
          puts "  Webhook setup error (non-fatal): #{e.message}"
        end
      end

      puts "\nDone! Gupshup channels are ready to receive messages."
    end
  end
end