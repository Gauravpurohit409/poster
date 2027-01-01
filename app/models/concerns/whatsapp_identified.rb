# A WhatsApp person is known by a phone number, a business-scoped user id
# (BSUID), or both.
module WhatsappIdentified
  extend ActiveSupport::Concern

  included do
    class_attribute :phone_column, instance_writer: false, default: :phone_number
    class_attribute :bsuid_column, instance_writer: false, default: :bsuid

    before_validation :normalize_identity
    validate :phone_or_bsuid_present
  end

  class_methods do
    def identified_by(phone:, bsuid:)
      self.phone_column = phone
      self.bsuid_column = bsuid
    end

    # Rows that carry any of the given numbers or ids.
    def for_identity(phones: nil, bsuids: nil)
      numbers = Array(phones).filter_map { |phone| PhoneNumbers.normalize(phone).presence }
      ids = Array(bsuids).filter_map(&:presence)
      where(arel_table[phone_column].in(numbers).or(arel_table[bsuid_column].in(ids)))
    end
  end

  private

  def normalize_identity
    self[phone_column] = PhoneNumbers.normalize(self[phone_column]).presence
    self[bsuid_column] = self[bsuid_column].to_s.strip.presence
  end

  def phone_or_bsuid_present
    errors.add(phone_column, :blank) if self[phone_column].blank? && self[bsuid_column].blank?
  end
end
