class ContactAttribute < ApplicationRecord
  belongs_to :contact

  before_validation :normalize_key

  validates :key, presence: true, length: { maximum: 40 }, uniqueness: { scope: :contact_id, case_sensitive: false }
  validates :value, length: { maximum: 200 }, allow_blank: true

  private

  def normalize_key
    self.key = key.to_s.strip.presence
  end
end
