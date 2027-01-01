class ContactAttributeDefinition < ApplicationRecord
  belongs_to :project

  before_validation :normalize_fields

  validates :key, presence: true, length: { maximum: 40 }
  validates :label, presence: true, length: { maximum: 80 }
  validate :key_unique_in_project
  validate :key_is_not_reserved

  def self.find_or_create_for!(project:, key:, label: nil)
    cleaned = key.to_s.strip
    return if cleaned.blank?

    project.contact_attribute_definitions.where("LOWER(key) = ?", cleaned.downcase).first ||
      project.contact_attribute_definitions.create!(key: cleaned, label: label.presence || cleaned, position: project.contact_attribute_definitions.count)
  end

  private

  def normalize_fields
    self.key = key.to_s.strip.presence
    self.label = label.to_s.strip.presence || key
  end

  def key_unique_in_project
    return if key.blank? || project_id.blank?

    scope = project.contact_attribute_definitions.where("LOWER(key) = ?", key.downcase)
    scope = scope.where.not(id: id) if persisted?
    errors.add(:key, "is already used on this project") if scope.exists?
  end

  def key_is_not_reserved
    return if key.blank?
    return unless UserAttribute.reserved?(key)

    errors.add(:key, "is reserved for a built-in user attribute")
  end
end
