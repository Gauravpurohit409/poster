module Inbox
  class ConfirmationSender
    def self.call(account:, to:, body:, kind:)
      new(account: account, to: to, body: body, kind: kind).call
    end

    def initialize(account:, to:, body:, kind:)
      @account = account
      @to = to
      @body = body.to_s
      @kind = kind
    end

    def call
      return if @body.blank? || @account.nil?
      # The client fakes a send for any account that is not live, which would
      # record a confirmation a restricted number never sent.
      return unless @account.demo_mode? || @account.live?

      text = render_body
      result = Meta::Client.new(@account).send_text_message(to: @to.phone, recipient: @to.bsuid, body: text)
      message_id = result.dig("messages", 0, "id")
      OutboundMessage.create!(
        project: @account.project,
        whatsapp_account: @account,
        to_number: @to.phone,
        to_bsuid: @to.bsuid,
        body: text,
        kind: @kind,
        message_id: message_id,
        status: "sent",
        sent_at: Time.current
      )
      Rails.logger.info("Sent #{@kind} to #{@to.masked} on project #{@account.project_id}")
      message_id
    rescue Meta::Client::Error => error
      Rails.logger.warn("Confirmation send failed for #{@to.masked}: #{error.class}")
      nil
    end

    private

    def render_body
      contact = Contact.where(project_id: @account.project_id).for_identity(phones: @to.phone, bsuids: @to.bsuid).first
      name = contact&.composed_name.presence || contact&.name.presence || ""
      first_name = contact&.first_name.presence || ""
      last_name = contact&.last_name.presence || ""
      number = contact&.phone_number.presence || @to.phone.to_s
      @body.gsub("{{name}}", name)
           .gsub("{$first_name}", first_name)
           .gsub("{$last_name}", last_name)
           .gsub("{$number}", number)
           .gsub("{$name}", name)
           .strip.first(1024)
    end
  end
end
