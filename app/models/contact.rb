class Contact < ApplicationRecord
  belongs_to :user

  before_validation :normalize_phone_number
  before_validation :blank_name_to_nil

  validates :phone_number, presence: true, uniqueness: { scope: :user_id, message: "is already on this workspace" }
  validates :name, length: { maximum: 80 }, allow_blank: true
  validate :phone_number_looks_valid

  def display_name
    name.presence || phone_number
  end

  private

  def normalize_phone_number
    self.phone_number = PhoneNumbers.normalize(phone_number)
  end

  def blank_name_to_nil
    self.name = name.to_s.strip.presence
  end

  def phone_number_looks_valid
    return if phone_number.blank?
    return if PhoneNumbers.valid?(phone_number)

    errors.add(:phone_number, "is not a phone number with a country code")
  end
end
