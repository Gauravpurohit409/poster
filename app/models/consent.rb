class Consent < ApplicationRecord
  SOURCES = %w[
    campaign_upload manual_entry inbound_message
    website_form whatsapp instagram portal walk_in referral other
  ].freeze

  include ProjectScoped

  before_validation { self.phone_number = PhoneNumbers.normalize(phone_number) }

  validates :phone_number, presence: true, uniqueness: { scope: :project_id }
  validates :source, inclusion: { in: SOURCES }
  validates :wording, :consented_at, presence: true

  scope :active, -> { where(revoked_at: nil) }

  def active?
    revoked_at.nil?
  end

  def self.record!(user: nil, project: nil, phone_number:, source:, wording:)
    project, user = resolve_scope(user, project)
    number = PhoneNumbers.normalize(phone_number)
    existing = find_by(project: project, phone_number: number)
    return existing if existing

    create!(project: project, user: user, phone_number: number, source: source, wording: wording, consented_at: Time.current)
  end

  def self.revoke!(user: nil, project: nil, phone_number:, reason:)
    project, user = resolve_scope(user, project)
    number = PhoneNumbers.normalize(phone_number)
    record = find_or_initialize_by(project: project, phone_number: number)
    record.user ||= user
    record.source ||= "inbound_message"
    record.wording ||= "Opted out by message"
    record.consented_at ||= Time.current
    record.revoked_at ||= Time.current
    record.revoked_reason = reason if record.revoked_reason.blank?
    record.save!
    record
  end

  def self.restore!(user: nil, project: nil, phone_number:)
    project, = resolve_scope(user, project)
    record = find_by(project: project, phone_number: PhoneNumbers.normalize(phone_number))
    record&.update!(revoked_at: nil, revoked_reason: nil)
    record
  end

  def self.resolve_scope(user, project)
    project = Project.resolve_scope(user: user, project: project)
    user ||= project&.owner
    [ project, user ]
  end
end
