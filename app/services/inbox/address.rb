module Inbox
  # Where a WhatsApp person can be reached: a phone number, a business-scoped
  # user id (BSUID), or both.
  Address = Data.define(:phone, :bsuid) do
    def initialize(phone: nil, bsuid: nil)
      super(phone: PhoneNumbers.normalize(phone).presence, bsuid: bsuid.to_s.strip.presence)
    end

    def blank?
      phone.nil? && bsuid.nil?
    end

    def masked
      value = phone || bsuid.to_s
      value.length < 4 ? "****" : "#{"*" * 4}#{value.last(4)}"
    end
  end
end
