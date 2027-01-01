module Inbox
  class ApplyInboundMessages
    def self.call(payload)
      new(payload).call
    end

    def initialize(payload)
      @value = payload["value"].is_a?(Hash) ? payload["value"] : {}
    end

    def call
      account = WhatsappAccount.find_by(phone_number_id: @value.dig("metadata", "phone_number_id").to_s)
      return if account.nil?

      Array(@value["messages"]).each { |message| apply(account, message) }
    end

    private

    def apply(account, message)
      id = message["id"].to_s
      return if id.blank? || InboundMessage.exists?(wa_message_id: id)

      from = PhoneNumbers.normalize(message["from"])
      text = text_of(message)
      received_at = Time.zone.at(message["timestamp"].to_i)
      InboundMessage.create!(
        whatsapp_account: account,
        wa_message_id: id,
        from_number: from,
        message_type: message["type"].presence || "text",
        body: text,
        received_at: received_at
      )

      contact = Contact.find_or_initialize_by(project: account.project, phone_number: from)
      contact.source = "inbound_message" if contact.new_record?
      contact.last_seen_at = received_at
      contact.save if contact.changed?

      setting = OptSetting.ensure_for!(account.project)
      word = normalize_word(text)
      if setting.opt_out_match?(word)
        Consent.revoke!(project: account.project, phone_number: from, reason: word)
        send_confirmation(account, setting, from, :opt_out)
      elsif setting.opt_in_match?(word)
        Consent.restore!(project: account.project, phone_number: from)
        send_confirmation(account, setting, from, :opt_in)
      end
    end

    def send_confirmation(account, setting, from, side)
      enabled = side == :opt_out ? setting.opt_out_reply_enabled? : setting.opt_in_reply_enabled?
      body = side == :opt_out ? setting.opt_out_reply : setting.opt_in_reply
      return unless enabled && body.present?

      ConfirmationSender.call(
        account: account,
        to: from,
        body: body,
        kind: side == :opt_out ? "opt_out_confirmation" : "opt_in_confirmation"
      )
    end

    def normalize_word(text)
      text.to_s.downcase.gsub(/[[:punct:]]/, "").squeeze(" ").strip
    end

    def text_of(message)
      message.dig("text", "body").presence || message.dig("button", "text").presence || message.dig("button", "payload")
    end
  end
end
