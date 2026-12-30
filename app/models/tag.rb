class Tag < ApplicationRecord
  belongs_to :user
  has_many :contact_tags, dependent: :destroy
  has_many :contacts, through: :contact_tags

  before_validation :normalize_name

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :user_id, case_sensitive: false }

  def self.find_or_create_for!(user:, name:)
    cleaned = name.to_s.strip
    return if cleaned.blank?

    user.tags.where("LOWER(name) = ?", cleaned.downcase).first || user.tags.create!(name: cleaned)
  end

  private

  def normalize_name
    self.name = name.to_s.strip.presence
  end
end
