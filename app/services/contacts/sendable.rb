module Contacts
  module Sendable
    module_function

    def excluded?(phone_number:, user: nil, project: nil)
      project, = Consent.resolve_scope(user, project)
      number = PhoneNumbers.normalize(phone_number)
      contact = Contact.find_by(project: project, phone_number: number)
      return true if contact&.blocked?

      # An opt-out sent under the contact's BSUID covers their number too.
      return true if Consent.where(project: project).for_identity(phones: number, bsuids: contact&.bsuid).where.not(revoked_at: nil).exists?

      MarketingSuppression.suppressed?(project: project, phone_number: number, bsuid: contact&.bsuid)
    end

    def filter(phone_numbers:, user: nil, project: nil)
      Array(phone_numbers).map { |number| PhoneNumbers.normalize(number) }.uniq.reject do |number|
        excluded?(user: user, project: project, phone_number: number)
      end
    end
  end
end
