module Profiles
  class AccountMatch
    def self.call(payload)
      new(payload).call
    end

    def initialize(payload)
      @payload = payload
    end

    def call
      account = WhatsappAccount.find_by(waba_id: waba_id)
      return if account.nil?
      return account if display_digits.blank?

      stored = digits(account.display_phone)
      return account if stored.blank?
      return account if stored == display_digits || stored.end_with?(display_digits) || display_digits.end_with?(stored)

      nil
    end

    private

    def waba_id
      @payload["waba_id"].presence || value["waba_id"]
    end

    def value
      @payload["value"].is_a?(Hash) ? @payload["value"] : {}
    end

    def display_digits
      digits(value["display_phone_number"])
    end

    def digits(value)
      value.to_s.gsub(/\D/, "")
    end
  end
end
