class ContactList < ApplicationRecord
  belongs_to :user
  has_many :list_members, dependent: :destroy
  has_many :contacts, through: :list_members

  before_validation :normalize_name

  validates :name, presence: true, length: { maximum: 80 }, uniqueness: { scope: :user_id, case_sensitive: false }

  private

  def normalize_name
    self.name = name.to_s.strip.presence
  end
end
