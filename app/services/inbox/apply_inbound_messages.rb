module Inbox
  class ApplyInboundMessages
    # Pass +account+ when the caller already knows it, as the demo sample does:
    # a demo workspace has no phone number id to match on. It is positional so a
    # bare hash argument is still read as the payload.
    def self.call(payload, account = nil)
      new(payload, account).call
    end

    def initialize(payload, account = nil)
      @value = payload["value"].is_a?(Hash) ? payload["value"] : {}
      @account = account
    end

    def call
      account = @account || WhatsappAccount.find_by(phone_number_id: @value.dig("metadata", "phone_number_id").to_s)
      return if account.nil?

      Array(@value["messages"]).each { |message| apply(account, message) }
    end

    private

    def apply(account, message)
      id = message["id"].to_s
      return if id.blank? || InboundMessage.exists?(wa_message_id: id)
      return ApplyIdentityChange.call(account: account, message: message) if message["type"] == "system"

      sender = Address.new(phone: message["from"], bsuid: message["from_user_id"])
      if sender.blank?
        Rails.logger.warn("Inbound message without a number or user id on project #{account.project_id}")
        return
      end

      setting = OptSetting.ensure_for!(account.project)
      store_once(id) do
        side = store(account, setting, message, id, sender)
        -> { send_confirmation(account, setting, sender, side) if side }
      end
    end

    # The message, contact, ad referral and any opt-out commit together, so a
    # retried webhook can never find the message saved without the rest.
    def store_once(wa_message_id)
      attempts = 0
      begin
        after_commit = ApplicationRecord.transaction { yield }
      rescue ActiveRecord::RecordNotUnique
        # Either another worker stored this message, or it created the same
        # contact first and a second try will find it.
        return if InboundMessage.exists?(wa_message_id: wa_message_id)

        attempts += 1
        retry if attempts < 2
        raise
      end
      after_commit.call
    end

    def store(account, setting, message, id, sender)
      text = text_of(message)
      received_at = Time.zone.at(message["timestamp"].to_i)
      referral = message["referral"].is_a?(Hash) ? message["referral"] : {}

      InboundMessage.create!(
        whatsapp_account: account,
        wa_message_id: id,
        from_number: sender.phone,
        from_bsuid: sender.bsuid,
        message_type: message["type"].presence || "text",
        body: text,
        received_at: received_at
      )

      contact = ResolveContact.call(
        project: account.project,
        sender: sender,
        profile: profile_of(sender),
        received_at: received_at,
        from_ad: referral["source_id"].present?
      )
      record_referral(contact, referral, received_at)
      apply_keyword(account.project, setting, contact, sender, normalize_word(text))
    end

    def record_referral(contact, referral, received_at)
      return if contact.nil? || referral["source_id"].blank?

      type = referral["source_type"].to_s
      contact.ad_referrals.create!(
        project: contact.project,
        source_id: referral["source_id"].to_s,
        source_type: AdReferral::SOURCE_TYPES.include?(type) ? type : "ad",
        headline: referral["headline"].to_s.strip.first(255).presence,
        ctwa_clid: referral["ctwa_clid"].presence,
        received_at: received_at
      )
    end

    def apply_keyword(project, setting, contact, sender, word)
      phone = sender.phone || contact&.phone_number
      bsuid = sender.bsuid || contact&.bsuid
      if setting.opt_out_match?(word)
        Consent.revoke!(project: project, phone_number: phone, bsuid: bsuid, reason: word)
        :opt_out
      elsif setting.opt_in_match?(word)
        Consent.restore!(project: project, phone_number: phone, bsuid: bsuid)
        :opt_in
      end
    end

    def profile_of(sender)
      entry = Array(@value["contacts"]).find do |row|
        (sender.bsuid && row["user_id"] == sender.bsuid) ||
          (sender.phone && PhoneNumbers.normalize(row["wa_id"]) == sender.phone)
      end
      entry["profile"] if entry && entry["profile"].is_a?(Hash)
    end

    def send_confirmation(account, setting, sender, side)
      enabled = side == :opt_out ? setting.opt_out_reply_enabled? : setting.opt_in_reply_enabled?
      body = side == :opt_out ? setting.opt_out_reply : setting.opt_in_reply
      return unless enabled && body.present?

      ConfirmationSender.call(
        account: account,
        to: sender,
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
