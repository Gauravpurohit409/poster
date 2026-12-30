module Contacts
  module Sendable
    module_function

    def excluded?(user:, phone_number:)
      number = PhoneNumbers.normalize(phone_number)
      contact = Contact.find_by(user: user, phone_number: number)
      return true if contact&.blocked?

      consent = Consent.find_by(user: user, phone_number: number)
      return true if consent&.revoked_at.present?

      MarketingSuppression.suppressed?(user: user, phone_number: number)
    end

    def filter(user:, phone_numbers:)
      Array(phone_numbers).map { |number| PhoneNumbers.normalize(number) }.uniq.reject do |number|
        excluded?(user: user, phone_number: number)
      end
    end
  end
end
