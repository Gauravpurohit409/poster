module Inbox
  # Finds or creates the one contact behind an inbound message, matching on the
  # number and the BSUID so the same person is not listed twice.
  class ResolveContact
    def self.call(project:, sender:, profile:, received_at:, from_ad:)
      new(project: project, sender: sender, profile: profile, received_at: received_at, from_ad: from_ad).call
    end

    def initialize(project:, sender:, profile:, received_at:, from_ad:)
      @project = project
      @phone = sender.phone if PhoneNumbers.valid?(sender.phone)
      @bsuid = sender.bsuid
      @profile = profile
      @received_at = received_at
      @from_ad = from_ad
    end

    def call
      return if @phone.nil? && @bsuid.nil?

      contact = existing_contact || @project.contacts.new(source: @from_ad ? "whatsapp_ad" : "inbound_message")
      contact.phone_number = @phone if @phone
      contact.bsuid = @bsuid if @bsuid
      apply_profile(contact)
      contact.last_seen_at = [ contact.last_seen_at, @received_at ].compact.max
      contact.save! if contact.changed?
      Consent.link!(project: @project, phone_number: @phone, bsuid: @bsuid)
      carry_over_suppression
      contact
    end

    private

    def existing_contact
      by_phone = @phone && @project.contacts.find_by(phone_number: @phone)
      by_bsuid = @bsuid && @project.contacts.find_by(bsuid: @bsuid)
      return by_phone || by_bsuid unless by_phone && by_bsuid && by_phone != by_bsuid

      if by_bsuid.phone_number.blank?
        Contacts::Merge.call(from: by_bsuid, into: by_phone)
      else
        # The BSUID now belongs to a different number.
        by_bsuid.update_columns(bsuid: nil)
        by_phone
      end
    end

    # Meta sends the profile block with the message; a username is always in it
    # when the person has one.
    def apply_profile(contact)
      return if @profile.nil?

      contact.username = @profile["username"].to_s.strip.presence
      contact.fill_name_from_profile(@profile["name"])
    end

    def carry_over_suppression
      return unless @phone && @bsuid
      return unless MarketingSuppression.suppressed?(project: @project, phone_number: @phone, bsuid: @bsuid)

      MarketingSuppression.record!(project: @project, phone_number: @phone, bsuid: @bsuid)
    end
  end
end
