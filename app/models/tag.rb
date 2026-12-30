class Tag < ApplicationRecord
  include ProjectScoped
  has_many :contact_tags, dependent: :destroy
  has_many :contacts, through: :contact_tags

  before_validation :normalize_name

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :project_id, case_sensitive: false }

  def self.find_or_create_for!(name:, user: nil, project: nil)
    cleaned = name.to_s.strip
    return if cleaned.blank?

    project = Project.resolve_scope(user: user, project: project)
    project.tags.where("LOWER(name) = ?", cleaned.downcase).first || project.tags.create!(name: cleaned, user: project.owner)
  end

  private

  def normalize_name
    self.name = name.to_s.strip.presence
  end
end
