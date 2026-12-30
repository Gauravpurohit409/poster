class ContactList < ApplicationRecord
  include ProjectScoped
  has_many :list_members, dependent: :destroy
  has_many :contacts, through: :list_members

  before_validation :normalize_name

  validates :name, presence: true, length: { maximum: 80 }, uniqueness: { scope: :project_id, case_sensitive: false }

  private

  def normalize_name
    self.name = name.to_s.strip.presence
  end
end
