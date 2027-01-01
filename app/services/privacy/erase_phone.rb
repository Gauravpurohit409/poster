module Privacy
  module ErasePhone
    module_function

    # Removes a person from this project, found by number or by WhatsApp user id
    # (BSUID). An existing opt-out is kept only as a hash so later marketing from
    # the same project still does not send.
    def call(phone_number: nil, bsuid: nil, user: nil, project: nil)
      project, user = Consent.resolve_scope(user, project)
      address = Inbox::Address.new(phone: phone_number, bsuid: bsuid)
      raise ArgumentError, "Give a phone number or a WhatsApp user id" if address.blank?

      contacts = project.contacts.for_identity(phones: address.phone, bsuids: address.bsuid).to_a
      consents = project.consents.for_identity(phones: address.phone, bsuids: address.bsuid).to_a
      phones = [ address.phone, *contacts.map(&:phone_number), *consents.map(&:phone_number) ].compact.uniq
      bsuids = [ address.bsuid, *contacts.map(&:bsuid), *consents.map(&:bsuid) ].compact.uniq

      if consents.any? { |consent| !consent.active? }
        phones.each { |phone| MarketingSuppression.record!(project: project, user: user, phone_number: phone) }
        bsuids.each { |id| MarketingSuppression.record!(project: project, user: user, bsuid: id) }
      end

      project.consents.for_identity(phones: phones, bsuids: bsuids).find_each(&:destroy!)
      project.contacts.for_identity(phones: phones, bsuids: bsuids).find_each(&:destroy!)

      CampaignRecipient.joins(:campaign).where(campaigns: { project_id: project.id }, phone_number: phones).delete_all

      account = project.whatsapp_account
      account.inbound_messages.for_identity(phones: phones, bsuids: bsuids).delete_all if account
      project.outbound_messages.for_identity(phones: phones, bsuids: bsuids).delete_all
    end
  end
end
