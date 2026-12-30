class ProjectInvite < ApplicationRecord
  belongs_to :project
  belongs_to :invited_by, class_name: "User"

  before_validation :normalize_email
  before_validation :ensure_token

  validates :email, presence: true
  validates :role, inclusion: { in: Membership::ROLES }
  validates :token, presence: true, uniqueness: true

  scope :pending, -> { where(accepted_at: nil) }

  def accept!(user)
    raise ActiveRecord::RecordInvalid, self unless user.email.casecmp?(email)

    transaction do
      membership = project.memberships.find_or_initialize_by(user: user)
      membership.role = role if membership.new_record?
      membership.save!
      update!(accepted_at: Time.current)
      membership
    end
  end

  private

  def normalize_email
    self.email = email.to_s.strip.downcase
  end

  def ensure_token
    self.token = SecureRandom.urlsafe_base64(24) if token.blank?
  end
end
