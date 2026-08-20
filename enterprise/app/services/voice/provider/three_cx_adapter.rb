# frozen_string_literal: true

module Voice
  module Provider
    class ThreeCxAdapter
      attr_reader :channel

      def initialize(channel)
        @channel = channel
        @access_token = nil
      end

      def initiate_call(to:)
        config = channel.provider_config_hash
        
        # Get OAuth2 access token
        authenticate(config)
        
        # Initiate the call using 3CX XAPI
        extension = config['extension']
        response = make_call_request(config, extension, to)
        
        {
          call_id: response['Id'] || response['CallId'],
          status: 'initiated'
        }
      rescue StandardError => e
        Rails.logger.error("3CX call initiation failed: #{e.message}")
        Rails.logger.error("Config: api_url=#{config['api_url']}, username=#{config['username']}, extension=#{config['extension']}")
        raise "Failed to initiate 3CX call: #{e.message}"
      end

      private

      def authenticate(config)
        # 3CX v20 uses OAuth2 with client_credentials grant
        uri = URI("#{config['api_url']}/connect/token")
        
        Rails.logger.info("3CX Auth Request: #{uri}")
        Rails.logger.info("3CX client_id: #{config['username']}")
        
        request = Net::HTTP::Post.new(uri)
        request['Content-Type'] = 'application/x-www-form-urlencoded'
        request.body = URI.encode_www_form({
          client_id: config['username'],
          client_secret: config['api_key'],
          grant_type: 'client_credentials'
        })

        response = make_http_request(uri, request)
        
        Rails.logger.info("3CX Auth Response Code: #{response.code}")
        Rails.logger.info("3CX Auth Response Body: #{response.body}")
        
        if response.body.nil? || response.body.strip.empty?
          raise "3CX authentication failed: Empty response from server. Check API URL: #{config['api_url']}"
        end
        
        response_data = JSON.parse(response.body)
        
        if response.code == '200' && response_data['access_token']
          @access_token = response_data['access_token']
          Rails.logger.info("3CX authentication successful")
        else
          error_msg = response_data['error_description'] || response_data['error'] || 'Unknown error'
          raise "3CX authentication failed: #{error_msg}"
        end
      rescue JSON::ParserError => e
        Rails.logger.error("3CX JSON Parse Error: #{e.message}")
        Rails.logger.error("Response body was: #{response&.body}")
        raise "3CX authentication failed: Invalid JSON response (#{e.message})"
      end

      def make_call_request(config, extension, destination)
        # First, try to get devices for the extension
        devices = get_extension_devices(config, extension)
        
        # If we have devices, use the first one; otherwise try simplified endpoint
        if devices && !devices.empty?
          device_id = devices.first['id']
          uri = URI("#{config['api_url']}/callcontrol/#{extension}/devices/#{device_id}/makecall")
          Rails.logger.info("3CX Using deviceId: #{device_id}")
        else
          # Try simplified endpoint for single-device extensions
          uri = URI("#{config['api_url']}/callcontrol/#{extension}/makecall")
          Rails.logger.info("3CX Using simplified endpoint (no device specified)")
        end
        
        request = Net::HTTP::Post.new(uri)
        request['Content-Type'] = 'application/json'
        request['Authorization'] = "Bearer #{@access_token}"
        
        # Call Control API format
        request.body = {
          Destination: destination
        }.to_json

        Rails.logger.info("3CX CallControl Request: #{uri}")
        Rails.logger.info("3CX CallControl Body: destination=#{destination}")

        response = make_http_request(uri, request)
        
        Rails.logger.info("3CX CallControl Response Code: #{response.code}")
        Rails.logger.info("3CX CallControl Response Body: #{response.body}")
        
        # Call Control API might return empty body on success
        if response.code == '200' || response.code == '201' || response.code == '204'
          Rails.logger.info("3CX call initiated successfully via CallControl API")
          # Return a basic response if body is empty
          return { 'CallId' => "#{extension}-#{Time.now.to_i}", 'Status' => 'initiated' } if response.body.nil? || response.body.strip.empty?
          
          response_data = JSON.parse(response.body)
          return response_data
        end
        
        # Handle error responses
        if response.body.nil? || response.body.strip.empty?
          raise "3CX call failed: HTTP #{response.code} with empty response"
        end
        
        response_data = JSON.parse(response.body)
        error_msg = response_data['error'] || response_data['message'] || 'Unknown error'
        raise "3CX call request failed (#{response.code}): #{error_msg}"
      rescue JSON::ParserError => e
        Rails.logger.error("3CX CallControl JSON Parse Error: #{e.message}")
        Rails.logger.error("Response body was: #{response&.body}")
        
        # If it's a success code but bad JSON, consider it successful
        if response.code == '200' || response.code == '201' || response.code == '204'
          Rails.logger.info("Call initiated despite JSON parse error (success code)")
          return { 'CallId' => "#{extension}-#{Time.now.to_i}", 'Status' => 'initiated' }
        end
        
        raise "3CX call failed: Invalid JSON response (#{e.message})"
      end

      def get_extension_devices(config, extension)
        # Get DN state to retrieve available devices
        uri = URI("#{config['api_url']}/callcontrol/#{extension}")
        
        request = Net::HTTP::Get.new(uri)
        request['Authorization'] = "Bearer #{@access_token}"
        
        response = make_http_request(uri, request)
        
        Rails.logger.info("3CX Get Devices Response Code: #{response.code}")
        
        if response.code == '200' && response.body && !response.body.strip.empty?
          data = JSON.parse(response.body)
          devices = data['devices'] || []
          Rails.logger.info("3CX Found #{devices.length} device(s) for extension #{extension}")
          return devices
        end
        
        Rails.logger.warn("3CX Could not get devices for extension #{extension}")
        nil
      rescue StandardError => e
        Rails.logger.error("3CX Get devices error: #{e.message}")
        nil
      end

      def make_http_request(uri, request)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == 'https'
        
        # For development/self-signed certificates
        http.verify_mode = OpenSSL::SSL::VERIFY_NONE if Rails.env.development?
        
        http.read_timeout = 30
        http.open_timeout = 10
        
        http.request(request)
      end

      def provider_config_hash
        channel.provider_config
      end
    end
  end
end
