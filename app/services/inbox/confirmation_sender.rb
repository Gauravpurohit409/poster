module Inbox
  class ConfirmationSender
    def self.call(account:, to:, body:, kind:)
      new(account: account, to: to, body: body, kind: kind).call
    end

    def initialize(account:, to:, body:, kind:)
      @account = account
      @to = PhoneNumbers.normalize(to)
      @body = body.to_s
      @kind = kind
    end

    def call
      return if @body.blank? || @account.nil?

      text = render_body
      result = Meta::Client.new(@account).send_text_message(to: @to, body: text)
      message_id = result.dig("messages", 0, "id")
      OutboundMessage.create!(
        project: @account.project,
        whatsapp_account: @account,
        to_number: @to,
        body: text,
        kind: @kind,
        message_id: message_id,
        status: "sent",
        sent_at: Time.current
      )
      Rails.logger.info("Sent #{@kind} to #{masked_number} on project #{@account.project_id}")
      message_id
    rescue Meta::Client::Error => error
      Rails.logger.warn("Confirmation send failed for #{masked_number}: #{error.class}")
      nil
    end

    private

    def render_body
      contact = Contact.find_by(project_id: @account.project_id, phone_number: @to)
      name = contact&.composed_name.presence || contact&.name.presence || ""
      first_name = contact&.first_name.presence || ""
      last_name = contact&.last_name.presence || ""
      number = contact&.phone_number.presence || @to
      @body.gsub("{{name}}", name)
           .gsub("{$first_name}", first_name)
           .gsub("{$last_name}", last_name)
           .gsub("{$number}", number)
           .gsub("{$name}", name)
           .strip.first(1024)
    end

    def masked_number
      digits = @to.to_s
      return "****" if digits.length < 4

      "#{'*' * (digits.length - 4)}#{digits.last(4)}"
    end
  end
end
