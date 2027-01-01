module Contacts
  class SyncDirectory
    def self.call(scope)
      new(scope).call
    end

    def initialize(scope)
      if scope.is_a?(Project)
        @project = scope
      else
        @project = Project.resolve_scope(user: scope)
      end
    end

    def call
      consents = @project.consents.where.not(phone_number: nil).to_a
      inbound = inbound_last_seen
      recipients = recipient_numbers

      consents.each do |consent|
        upsert(
          phone_number: consent.phone_number,
          source: consent.source,
          last_seen_at: inbound[consent.phone_number] || consent.consented_at
        )
      end

      inbound.each do |phone, seen_at|
        upsert(phone_number: phone, source: "inbound_message", last_seen_at: seen_at)
      end

      recipients.each do |phone|
        upsert(phone_number: phone, source: "campaign_upload", last_seen_at: inbound[phone])
      end
    end

    private

    def inbound_last_seen
      @project.inbound_messages.where.not(from_number: nil).group(:from_number).maximum(:received_at)
    end

    def recipient_numbers
      CampaignRecipient.joins(:campaign).where(campaigns: { project_id: @project.id }).distinct.pluck(:phone_number)
    end

    def upsert(phone_number:, source:, last_seen_at:)
      number = PhoneNumbers.normalize(phone_number)
      return unless PhoneNumbers.valid?(number)

      contact = @project.contacts.find_or_initialize_by(phone_number: number)
      contact.source = source if contact.new_record?
      contact.source = "manual_entry" if contact.source.blank?
      if last_seen_at.present? && (contact.last_seen_at.blank? || last_seen_at > contact.last_seen_at)
        contact.last_seen_at = last_seen_at
      end
      contact.save! if contact.new_record? || contact.changed?
    end
  end
end
