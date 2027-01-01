module Inbox
  class SessionReply
    WINDOW = 24.hours

    def self.call(account:, user:, to:, body:)
      new(account: account, user: user, to: to, body: body).call
    end

    def initialize(account:, user:, to:, body:)
      @account = account
      @user = user
      @to = PhoneNumbers.normalize(to)
      @body = body.to_s.strip
    end

    def call
      raise ArgumentError, "Write a reply before sending." if @body.blank?
      raise ArgumentError, "Replies can be up to 1024 characters." if @body.length > 1024
      raise ArgumentError, "A free-form reply needs a customer message in the last 24 hours. Campaign templates stay on the campaign screens." unless inside_window?

      result = Meta::Client.new(@account).send_text_message(to: @to, body: @body)
      OutboundMessage.create!(
        project: @account.project,
        whatsapp_account: @account,
        user: @user,
        to_number: @to,
        body: @body,
        kind: "chat",
        message_id: result.dig("messages", 0, "id"),
        status: "sent",
        sent_at: Time.current
      )
    end

    def self.inside_window?(account, phone)
      last = account.inbound_messages.where(from_number: PhoneNumbers.normalize(phone)).maximum(:received_at)
      last.present? && last >= WINDOW.ago
    end

    private

    def inside_window?
      self.class.inside_window?(@account, @to)
    end
  end
end
