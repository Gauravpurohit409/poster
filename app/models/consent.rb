class Consent < ApplicationRecord
  SOURCES = %w[
    campaign_upload manual_entry inbound_message
    website_form whatsapp instagram portal walk_in referral other
  ].freeze

  include ProjectScoped
  include WhatsappIdentified

  validates :phone_number, uniqueness: { scope: :project_id, allow_nil: true }
  validates :bsuid, uniqueness: { scope: :project_id, allow_nil: true }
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

  # Leaves both the number and the BSUID covered, so the opt-out holds however
  # the person is next identified.
  def self.revoke!(user: nil, project: nil, phone_number: nil, bsuid: nil, reason:)
    project, user = resolve_scope(user, project)
    number = PhoneNumbers.normalize(phone_number).presence
    records = where(project: project).for_identity(phones: number, bsuids: bsuid).to_a

    if number && records.none? { |record| record.phone_number == number }
      open = records.find { |record| record.phone_number.nil? }
      open ? open.phone_number = number : records << new(project: project, user: user, phone_number: number)
    end
    if records.empty? || (bsuid.present? && records.none? { |record| record.bsuid == bsuid })
      records << new(project: project, user: user) if records.empty?
      holder = records.find { |record| record.phone_number == number } || records.first
      holder.bsuid = bsuid
    end

    records.each do |record|
      record.user ||= user
      record.source ||= "inbound_message"
      record.wording ||= "Opted out by message"
      record.consented_at ||= Time.current
      record.revoked_at ||= Time.current
      record.revoked_reason = reason if record.revoked_reason.blank?
      record.save!
    end
    records.find { |record| record.phone_number == number } || records.first
  end

  def self.restore!(user: nil, project: nil, phone_number: nil, bsuid: nil)
    project, = resolve_scope(user, project)
    records = where(project: project).for_identity(phones: phone_number, bsuids: bsuid).to_a
    records.each { |record| record.update!(revoked_at: nil, revoked_reason: nil) }
    records.first
  end

  # Records that a number and a BSUID are the same person, so an opt-out made
  # under either one covers both. Never creates an opt-in.
  def self.link!(project:, phone_number:, bsuid:)
    number = PhoneNumbers.normalize(phone_number).presence
    return if number.nil? || bsuid.blank?

    records = where(project: project).for_identity(phones: number, bsuids: bsuid).to_a
    by_phone = records.find { |record| record.phone_number == number }
    by_bsuid = records.find { |record| record.bsuid == bsuid }

    if by_phone && by_bsuid && by_phone != by_bsuid
      by_phone.take_opt_out_from(by_bsuid)
      by_bsuid.phone_number ? by_bsuid.update!(bsuid: nil) : by_bsuid.destroy!
      by_phone.update!(bsuid: bsuid)
    elsif by_phone
      by_phone.update!(bsuid: bsuid)
    elsif by_bsuid && by_bsuid.phone_number.nil?
      by_bsuid.update!(phone_number: number)
    elsif by_bsuid && !by_bsuid.active?
      # The person opted out under another number. Keep that one and add this one.
      copy = by_bsuid.dup
      by_bsuid.update!(bsuid: nil)
      copy.update!(phone_number: number)
    end
  end

  def self.reassign_bsuid!(project:, from:, to:)
    old = where(project: project).find_by(bsuid: from)
    return if old.nil?

    current = where(project: project).find_by(bsuid: to)
    return old.update!(bsuid: to) if current.nil?

    current.take_opt_out_from(old)
    current.save!
    old.phone_number ? old.update!(bsuid: nil) : old.destroy!
  end

  def take_opt_out_from(other)
    return unless other.revoked_at && !revoked_at

    assign_attributes(revoked_at: other.revoked_at, revoked_reason: other.revoked_reason)
  end

  def self.resolve_scope(user, project)
    project = Project.resolve_scope(user: user, project: project)
    user ||= project&.owner
    [ project, user ]
  end
end
