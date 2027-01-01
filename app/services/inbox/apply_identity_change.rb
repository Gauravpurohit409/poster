module Inbox
  # Meta regenerates a BSUID when a person changes their number and reports it as
  # a system message. Their contact, opt-out and thread move to the new id.
  class ApplyIdentityChange
    TYPES = %w[user_changed_number user_changed_user_id].freeze

    def self.call(account:, message:)
      new(account: account, message: message).call
    end

    def initialize(account:, message:)
      @account = account
      @project = account.project
      system = message["system"].is_a?(Hash) ? message["system"] : {}
      @type = system["type"]
      @previous = Address.new(phone: message["from"], bsuid: system["previous_user_id"])
      @current = Address.new(phone: system["wa_id"], bsuid: system["user_id"])
    end

    def call
      return unless TYPES.include?(@type) && @current.bsuid

      ApplicationRecord.transaction do
        previous = previous_contact
        old_bsuid = @previous.bsuid || previous&.bsuid
        next if old_bsuid == @current.bsuid

        contact = surviving_contact(previous)
        contact&.update!(bsuid: @current.bsuid, **new_phone_for(contact))
        move_records(old_bsuid) if old_bsuid
        Consent.link!(project: @project, phone_number: contact.phone_number, bsuid: @current.bsuid) if contact
      end
    end

    private

    def previous_contact
      (@previous.bsuid && @project.contacts.find_by(bsuid: @previous.bsuid)) ||
        (@previous.phone && @project.contacts.find_by(phone_number: @previous.phone))
    end

    # A message under the new BSUID may have arrived first and made its own contact.
    def surviving_contact(previous)
      newer = @project.contacts.find_by(bsuid: @current.bsuid)
      return previous || newer if previous.nil? || newer.nil? || previous == newer
      return Contacts::Merge.call(from: newer, into: previous) if newer.phone_number.blank?
      return Contacts::Merge.call(from: previous, into: newer) if previous.phone_number.blank?

      previous.update!(bsuid: nil)
      newer
    end

    def new_phone_for(contact)
      phone = @current.phone
      return {} unless PhoneNumbers.valid?(phone) && !@project.contacts.where(phone_number: phone).where.not(id: contact.id).exists?

      { phone_number: phone }
    end

    def move_records(old_bsuid)
      @account.inbound_messages.where(from_bsuid: old_bsuid).update_all(from_bsuid: @current.bsuid)
      @account.outbound_messages.where(to_bsuid: old_bsuid).update_all(to_bsuid: @current.bsuid)
      Consent.reassign_bsuid!(project: @project, from: old_bsuid, to: @current.bsuid)
      return unless MarketingSuppression.suppressed?(project: @project, bsuid: old_bsuid)

      MarketingSuppression.record!(project: @project, bsuid: @current.bsuid)
    end
  end
end
