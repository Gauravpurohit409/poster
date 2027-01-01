module Inbox
  # Live Chat threads, one per person. Messages that carry a number and messages
  # that carry only a BSUID join the same thread through the contact.
  class Conversations
    LIMIT = 100
    Message = Data.define(:direction, :body, :at, :kind, :phone, :bsuid)

    Conversation = Struct.new(:contact, :messages, keyword_init: true) do
      def phone
        contact&.phone_number || messages.reverse_each.filter_map(&:phone).first
      end

      def bsuid
        contact&.bsuid || messages.reverse_each.filter_map(&:bsuid).first
      end

      def title
        contact&.display_name || phone || "WhatsApp user"
      end

      # The line under the title: how this person is known besides their name.
      def identity_line
        handle = contact&.handle
        return [ handle, "Phone number not shared" ].compact.join(" · ") if phone.nil?

        [ phone, handle ].compact.reject { |part| part == title }.join(" · ")
      end

      def link_params
        phone ? { number: phone } : { bsuid: bsuid }
      end

      def matches?(number:, bsuid:)
        (number.present? && (self.phone == number || messages.any? { |message| message.phone == number })) ||
          (bsuid.present? && (self.bsuid == bsuid || messages.any? { |message| message.bsuid == bsuid }))
      end

      def referrals
        contact ? contact.ad_referrals.sort_by(&:received_at).reverse : []
      end

      def preview
        messages.last.body
      end

      def search_text
        [ title, contact&.handle, phone, referrals.map(&:headline) ].flatten.compact.join(" ")
      end
    end

    def self.call(account:)
      new(account: account).call
    end

    def initialize(account:)
      @account = account
      @project = account.project
    end

    def call
      messages = inbound + outbound
      index_contacts(messages)
      threads = messages.group_by { |message| contact_for(message)&.id || message.phone || message.bsuid }
      conversations = threads.values.map do |thread|
        thread = thread.sort_by(&:at)
        Conversation.new(contact: thread.reverse_each.filter_map { |message| contact_for(message) }.first, messages: thread)
      end
      conversations.sort_by { |conversation| conversation.messages.last.at }.reverse
    end

    private

    def inbound
      @account.inbound_messages.order(received_at: :desc).limit(LIMIT).map do |row|
        body = row.body.presence || "#{row.message_type.humanize} message (not shown here)"
        Message.new(direction: "in", body: body, at: row.received_at, kind: nil, phone: row.from_number, bsuid: row.from_bsuid)
      end
    end

    def outbound
      @project.outbound_messages.order(sent_at: :desc).limit(LIMIT).map do |row|
        Message.new(direction: "out", body: row.body, at: row.sent_at, kind: row.kind, phone: row.to_number, bsuid: row.to_bsuid)
      end
    end

    def index_contacts(messages)
      contacts = @project.contacts
        .for_identity(phones: messages.map(&:phone).uniq, bsuids: messages.map(&:bsuid).uniq)
        .includes(:ad_referrals)
        .to_a
      @by_phone = contacts.select(&:phone_number).index_by(&:phone_number)
      @by_bsuid = contacts.select(&:bsuid).index_by(&:bsuid)
    end

    def contact_for(message)
      (message.phone && @by_phone[message.phone]) || (message.bsuid && @by_bsuid[message.bsuid])
    end
  end
end
