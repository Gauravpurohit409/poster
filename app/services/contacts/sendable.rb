module Contacts
  module Sendable
    module_function

    def excluded?(phone_number:, user: nil, project: nil)
      project, = Consent.resolve_scope(user, project)
      number = PhoneNumbers.normalize(phone_number)
      contact = Contact.find_by(project: project, phone_number: number)
      return true if contact&.blocked?

      consent = Consent.find_by(project: project, phone_number: number)
      return true if consent&.revoked_at.present?

      MarketingSuppression.suppressed?(project: project, phone_number: number)
    end

    def filter(phone_numbers:, user: nil, project: nil)
      Array(phone_numbers).map { |number| PhoneNumbers.normalize(number) }.uniq.reject do |number|
        excluded?(user: user, project: project, phone_number: number)
      end
    end
  end
end
