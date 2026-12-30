module Privacy
  module ErasePhone
    module_function

    # Removes a person's number from this project. An existing opt-out is kept
    # only as a hash so later marketing from the same project still does not send.
    def call(phone_number:, user: nil, project: nil)
      project, user = Consent.resolve_scope(user, project)
      number = PhoneNumbers.normalize(phone_number)
      consent = Consent.find_by(project: project, phone_number: number)
      MarketingSuppression.record!(project: project, user: user, phone_number: number) if consent&.revoked_at.present?
      consent&.destroy!
      Contact.where(project: project, phone_number: number).find_each(&:destroy!)

      CampaignRecipient.joins(:campaign).where(campaigns: { project_id: project.id }, phone_number: number).delete_all

      account = project.whatsapp_account
      InboundMessage.where(whatsapp_account_id: account.id, from_number: number).delete_all if account
      OutboundMessage.where(project_id: project.id, to_number: number).delete_all
    end
  end
end
