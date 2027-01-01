require "faraday"

module Meta
  class Client
    class Error < StandardError
      attr_reader :code, :subcode, :fbtrace_id, :body

      def initialize(message, code: nil, subcode: nil, fbtrace_id: nil, body: nil)
        super(message)
        @code = code
        @subcode = subcode
        @fbtrace_id = fbtrace_id
        @body = body
      end

      # Builds the error from a Graph API error body, keeping the parts Meta
      # puts the real reason in (user title, user message, error_data details).
      def self.from_graph(data, fallback: "Meta rejected the request")
        error = data.is_a?(Hash) && data["error"].is_a?(Hash) ? data["error"] : {}
        message = error["error_user_msg"].presence || error["message"].presence || fallback
        title = error["error_user_title"].presence
        message = "#{title}. #{message}" if title && !message.start_with?(title)
        details = error.dig("error_data", "details").presence if error["error_data"].is_a?(Hash)
        message = "#{message} (#{details})" if details.is_a?(String) && !message.include?(details)
        new(message, code: error["code"], subcode: error["error_subcode"], fbtrace_id: error["fbtrace_id"], body: data)
      end

      # What to show a person: the reason plus the ids Meta support asks for.
      def display_message
        reference = [ ("code #{code}" if code.present?), ("subcode #{subcode}" if subcode.present?), ("trace #{fbtrace_id}" if fbtrace_id.present?) ].compact
        reference.any? ? "#{message} (Meta #{reference.join(", ")})" : message
      end

      def token_problem?
        code.to_s == "190"
      end
    end

    class RateLimitError < Error; end
    class UsernameChangeLimitError < Error; end

    # Error 10 for a send billed to a Messaging account the token cannot use.
    # Meta still calls it a "Paid Message Account" in the message.
    class MessagingAccountError < Error
      PATTERN = /Paid Message Account (\d+)/i

      def messaging_account_id
        message[PATTERN, 1]
      end

      def explain(connected_id:, first_id:)
        accounts = "Messaging account #{first_id}"
        accounts += " or the connected one, #{connected_id}" if first_id != connected_id
        text = "Meta would not send this because Poster's connection cannot use #{accounts}. " \
          "A Messaging account holds your templates and billing. Ask a business admin to check access to it in " \
          "Meta Business Suite under Settings, Accounts, Messaging accounts. If access looks right, disconnect " \
          "and connect again on the WhatsApp page."
        self.class.new(text, code: code, subcode: subcode, fbtrace_id: fbtrace_id, body: body)
      end
    end

    GRAPH_VERSION = ENV.fetch("META_GRAPH_VERSION", "v26.0")
    RATE_LIMIT_CODES = %w[130429 80007 131048 131056].freeze
    USERNAME_CHANGE_LIMIT_SUBCODE = "2655131"
    BUSINESS_PROFILE_FIELDS = "about,address,description,email,profile_picture_url,websites,vertical"
    DISPLAY_NAME_FIELDS = "verified_name,name_status,new_display_name,new_name_status"

    def initialize(account)
      @account = account
    end

    def demo?
      @account.nil? || @account.demo_mode? || !@account.live?
    end

    def submit_template(template)
      if demo?
        return {
          "id" => template.meta_template_id.presence || "demo_#{SecureRandom.hex(6)}",
          "status" => "PENDING",
          "category" => template.category
        }
      end

      payload = TemplatePayload.build(template, header_handle: (upload_header_sample(template) if template.media_type?))
      if template.meta_template_id.present?
        post(template.meta_template_id, payload)
      else
        post("#{@account.waba_id}/message_templates", payload)
      end
    end

    def send_template_message(to:, template:, parameters:, media: nil)
      if demo?
        return { "messages" => [ { "id" => "wamid.demo.#{SecureRandom.hex(12)}" } ] }
      end

      send_message(MessagePayload.build(template: template, to: to, parameters: parameters, media: media))
    end

    # +to+ is a phone number. +recipient+ is a business-scoped user id, used only
    # when there is no number.
    def send_text_message(body:, to: nil, recipient: nil)
      if demo?
        return { "messages" => [ { "id" => "wamid.demo.#{SecureRandom.hex(12)}" } ] }
      end

      # Without the plus sign Meta may prepend the business's own country code.
      address = to.present? ? { to: "+#{PhoneNumbers.normalize(to)}" } : { recipient: recipient }
      send_message(
        messaging_product: "whatsapp",
        recipient_type: "individual",
        **address,
        type: "text",
        text: { preview_url: false, body: body }
      )
    end

    def delete_template(template)
      return true if demo?

      response = connection.delete("#{@account.waba_id}/message_templates") do |request|
        request.params["name"] = template.name
      end
      interpret(response)
      true
    end

    def get(path, params: nil)
      interpret(connection.get(path) { |request| request.params.update(params) if params })
    rescue Faraday::Error => error
      raise Error.new("Could not reach Meta (#{error.message})")
    end

    def business_profile
      return demo_business_profile if demo?

      get("#{@account.phone_number_id}/whatsapp_business_profile", params: { fields: BUSINESS_PROFILE_FIELDS })
    end

    def update_business_profile(attributes)
      return { "success" => true } if demo?

      post("#{@account.phone_number_id}/whatsapp_business_profile", attributes.merge(messaging_product: "whatsapp"))
    end

    def display_name_status
      return demo_display_name if demo?

      get(@account.phone_number_id, params: { fields: DISPLAY_NAME_FIELDS })
    end

    def update_display_name(name)
      return { "success" => true } if demo?

      post(@account.phone_number_id, {}, params: { new_display_name: name })
    end

    def register_phone(pin)
      return { "success" => true } if demo?

      post("#{@account.phone_number_id}/register", { messaging_product: "whatsapp", pin: pin })
    end

    def username
      return demo_username if demo?

      get("#{@account.phone_number_id}/username")
    end

    def update_username(username, transfer_action: nil)
      return { "status" => "approved" } if demo?

      body = { username: username }
      body[:transfer_action] = transfer_action if transfer_action.present?
      post("#{@account.phone_number_id}/username", body)
    end

    def delete_username
      return { "success" => true } if demo?

      delete("#{@account.phone_number_id}/username")
    end

    def username_suggestions
      return demo_username_suggestions if demo?

      get("#{@account.phone_number_id}/username_suggestions")
    end

    def official_business_account
      return demo_official_business_account if demo?

      get("#{@account.phone_number_id}/official_business_account", params: { fields: "oba_status,status_message" })
    end

    def apply_official_business_account(attributes)
      return { "success" => true, "updated_status" => { "oba_status" => "PENDING", "status_message" => "Demo application received." } } if demo?

      post("#{@account.phone_number_id}/official_business_account", attributes)
    end

    def upload_profile_picture(data:, content_type:, filename:)
      return "demo:profile-picture" if demo?

      upload_binary(data: data, content_type: content_type, filename: filename, missing_handle: "Meta did not return a handle for the profile picture")
    end

    private

    # Meta picks the Messaging account from the token and number. The connected one
    # is named only after Meta picks one the token cannot use: naming it up front
    # would break accounts whose stored id is not the one they send through.
    # A refused send delivers nothing, so sending again cannot duplicate it.
    def send_message(payload)
      path = "#{@account.phone_number_id}/messages"
      connected_id = @account.waba_id
      begin
        post(path, payload)
      rescue MessagingAccountError => refused
        first_id = refused.messaging_account_id
        raise refused.explain(connected_id: connected_id, first_id: first_id) if first_id == connected_id

        begin
          post(path, payload.merge(messaging_account_id: connected_id))
        rescue MessagingAccountError => again
          raise again.explain(connected_id: connected_id, first_id: first_id)
        end
      end
    end

    # Meta's resumable upload API turns the sample file into the handle a media header example needs.
    def upload_header_sample(template)
      raise Error, "Set META_APP_ID so sample media can be uploaded to Meta" if AppConfig.app_id.blank?

      sample = HeaderSample.call(template)
      upload_binary(
        data: sample.data,
        content_type: sample.content_type,
        filename: sample.filename,
        missing_handle: "Meta did not return a handle for the sample media"
      )
    end

    def upload_binary(data:, content_type:, filename:, missing_handle:)
      app_id = AppConfig.app_id
      raise Error, "Set META_APP_ID so sample media can be uploaded to Meta" if app_id.blank?

      session = post("#{app_id}/uploads", {}, params: {
        file_name: filename,
        file_length: data.bytesize,
        file_type: content_type
      })
      response = upload_connection.post(session["id"], data) do |request|
        request.headers["Authorization"] = "OAuth #{@account.access_token}"
        request.headers["file_offset"] = "0"
        request.headers["Content-Type"] = "application/octet-stream"
      end
      handle = interpret(response)["h"]
      raise Error, missing_handle if handle.blank?

      handle
    rescue Faraday::Error => error
      raise Error.new("Could not reach Meta (#{error.message})")
    end

    def delete(path)
      interpret(connection.delete(path))
    rescue Faraday::Error => error
      raise Error.new("Could not reach Meta (#{error.message})")
    end

    def demo_profile
      WhatsappProfile.ensure_for(@account)
    end

    def demo_business_profile
      profile = demo_profile
      {
        "data" => [
          {
            "about" => profile.about,
            "address" => profile.address,
            "description" => profile.description,
            "email" => profile.email,
            "profile_picture_url" => profile.profile_picture_url,
            "websites" => Array(profile.websites),
            "vertical" => profile.vertical,
            "messaging_product" => "whatsapp"
          }
        ]
      }
    end

    def demo_display_name
      profile = demo_profile
      {
        "verified_name" => profile.display_name,
        "name_status" => profile.name_status,
        "new_display_name" => profile.new_display_name,
        "new_name_status" => profile.new_name_status
      }
    end

    def demo_username
      profile = demo_profile
      { "username" => profile.username, "status" => profile.username_status }.compact
    end

    def demo_username_suggestions
      { "data" => [ { "username_suggestions" => Array(demo_profile.username_suggestions) } ] }
    end

    def demo_official_business_account
      profile = demo_profile
      { "oba_status" => profile.oba_status, "status_message" => profile.oba_status_message }
    end

    def upload_connection
      @upload_connection ||= Faraday.new(url: "https://graph.facebook.com/#{GRAPH_VERSION}") do |builder|
        builder.response :json, content_type: /\bjson$/
        builder.options.timeout = 60
        builder.options.open_timeout = 8
        builder.adapter Faraday.default_adapter
      end
    end

    def post(path, body, params: nil)
      interpret(connection.post(path, body) { |request| request.params.update(params) if params })
    rescue Faraday::Error => error
      raise Error.new("Could not reach Meta (#{error.message})")
    end

    def interpret(response)
      data = response.body
      unreadable = false
      if data.is_a?(String) && data.present?
        begin
          data = JSON.parse(data)
        rescue JSON::ParserError
          unreadable = true
        end
      end
      data = {} unless data.is_a?(Hash)
      raise Error.new("Meta returned a response Marquee could not read (HTTP #{response.status})") if unreadable && response.success?
      return data if response.success?

      failure = Error.from_graph(data, fallback: "Meta rejected the request (HTTP #{response.status})")
      if failure.code.to_s == "130429" && failure.subcode.to_s == USERNAME_CHANGE_LIMIT_SUBCODE
        raise UsernameChangeLimitError.new(failure.message, code: failure.code, subcode: failure.subcode, fbtrace_id: failure.fbtrace_id, body: data)
      end
      if RATE_LIMIT_CODES.include?(failure.code.to_s)
        raise RateLimitError.new(failure.message, code: failure.code, subcode: failure.subcode, fbtrace_id: failure.fbtrace_id, body: data)
      end
      if failure.code.to_s == "10" && failure.message.match?(MessagingAccountError::PATTERN)
        raise MessagingAccountError.new(failure.message, code: failure.code, subcode: failure.subcode, fbtrace_id: failure.fbtrace_id, body: data)
      end

      raise failure
    end

    def connection
      @connection ||= Faraday.new(url: "https://graph.facebook.com/#{GRAPH_VERSION}") do |builder|
        builder.request :json
        builder.response :json, content_type: /\bjson$/
        builder.headers["Authorization"] = "Bearer #{@account.access_token}"
        builder.options.timeout = 20
        builder.options.open_timeout = 8
        builder.adapter Faraday.default_adapter
      end
    end
  end
end
