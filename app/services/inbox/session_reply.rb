module Inbox
  class SessionReply
    WINDOW = 24.hours

    def self.call(account:, user:, body:, to: nil, bsuid: nil)
      new(account: account, user: user, to: to, bsuid: bsuid, body: body).call
    end

    # The person's latest message if it is still inside the window. Their number
    # or BSUID on that message is where a free-form reply may go.
    def self.open_message(account, phone: nil, bsuid: nil)
      address = Address.new(phone: phone, bsuid: bsuid)
      contacts = contacts_for(account, address)
      account.inbound_messages
        .for_identity(
          phones: [ address.phone, *contacts.map(&:phone_number) ],
          bsuids: [ address.bsuid, *contacts.map(&:bsuid) ]
        )
        .where(received_at: WINDOW.ago..)
        .order(received_at: :desc)
        .first
    end

    def self.contacts_for(account, address)
      account.project.contacts.for_identity(phones: address.phone, bsuids: address.bsuid).to_a
    end

    def initialize(account:, user:, to:, bsuid:, body:)
      @account = account
      @user = user
      @address = Address.new(phone: to, bsuid: bsuid)
      @body = body.to_s.strip
    end

    def call
      raise ArgumentError, "Write a reply before sending." if @body.blank?
      raise ArgumentError, "Replies can be up to 1024 characters." if @body.length > 1024
      raise ArgumentError, "This WhatsApp account cannot send right now. Check the WhatsApp page." unless @account.demo_mode? || @account.live?
      raise ArgumentError, "This person is blocked and cannot receive messages." if self.class.contacts_for(@account, @address).any?(&:blocked?)

      last = self.class.open_message(@account, phone: @address.phone, bsuid: @address.bsuid)
      raise ArgumentError, "A free-form reply needs a customer message in the last 24 hours. Campaign templates stay on the campaign screens." if last.nil?

      deliver(last)
    end

    private

    def deliver(last)
      result = Meta::Client.new(@account).send_text_message(to: last.from_number, recipient: last.from_bsuid, body: @body)
      OutboundMessage.create!(
        project: @account.project,
        whatsapp_account: @account,
        user: @user,
        to_number: last.from_number,
        to_bsuid: last.from_bsuid,
        body: @body,
        kind: "chat",
        message_id: result.dig("messages", 0, "id"),
        status: "sent",
        sent_at: Time.current
      )
    rescue Meta::Client::Error => error
      @account.update!(reconnect_required: true) if error.token_problem?
      raise
    end
  end
end
