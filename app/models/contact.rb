class Contact < ApplicationRecord
  OPT_IN_SOURCES = {
    "website_form" => "Website form",
    "whatsapp" => "WhatsApp",
    "instagram" => "Instagram",
    "portal" => "Portal",
    "walk_in" => "Walk-in",
    "referral" => "Referral",
    "other" => "Other"
  }.freeze

  DIRECTORY_SOURCES = {
    "manual_entry" => "Added by hand",
    "campaign_upload" => "Campaign upload",
    "inbound_message" => "Inbound reply",
    "whatsapp_ad" => "WhatsApp ad"
  }.freeze

  SOURCES = OPT_IN_SOURCES.merge(DIRECTORY_SOURCES).freeze

  include ProjectScoped
  include WhatsappIdentified

  has_many :ad_referrals, dependent: :destroy
  has_many :contact_tags, dependent: :destroy
  has_many :tags, through: :contact_tags
  has_many :list_members, dependent: :destroy
  has_many :contact_lists, through: :list_members
  has_many :contact_attributes, dependent: :destroy

  before_validation :normalize_person_names
  before_validation :default_source

  validates :phone_number, uniqueness: { scope: :project_id, message: "is already on this project", allow_nil: true }
  validates :bsuid, uniqueness: { scope: :project_id, allow_nil: true }
  validates :name, length: { maximum: 80 }, allow_blank: true
  validates :first_name, length: { maximum: 40 }, allow_blank: true
  validates :last_name, length: { maximum: 40 }, allow_blank: true
  validates :source, inclusion: { in: SOURCES.keys }
  validate :phone_number_looks_valid

  attr_accessor :tag_names, :list_id, :attribute_pairs, :require_opt_in_source

  def display_name
    composed_name.presence || name.presence || handle || phone_number.presence || "WhatsApp user"
  end

  def handle
    "@#{username}" if username.present?
  end

  # What to show where a number is expected. Username users may not share one.
  def number_label
    phone_number.presence || handle || "Number not shared"
  end

  # Fills the name from a WhatsApp profile only when the business has not set one.
  def fill_name_from_profile(profile_name)
    return if [ name, first_name, last_name ].any?(&:present?)

    first, last = profile_name.to_s.strip.split(/\s+/, 2)
    return if first.blank?

    self.first_name = first.first(40)
    self.last_name = last.to_s.first([ 40, 79 - first_name.length ].min).strip.presence
  end

  def composed_name
    [ first_name, last_name ].map { |part| part.to_s.strip.presence }.compact.join(" ").presence
  end

  def source_label
    SOURCES[source] || source.to_s.humanize
  end

  def blocked?
    blocked_at.present?
  end

  def consent_record
    return @consent_record if defined?(@consent_record)

    # A revoked record wins when the number and the BSUID each have one.
    @consent_record = Consent.where(project_id: project_id)
      .for_identity(phones: phone_number, bsuids: bsuid)
      .order(Arel.sql("revoked_at IS NULL"))
      .first
  end

  def consent_record=(record)
    @consent_record = record
  end

  def opted_out?
    consent_record&.revoked_at.present? || MarketingSuppression.suppressed?(project: project, phone_number: phone_number, bsuid: bsuid)
  end

  def opted_in?
    consent_record&.active? && !opted_out?
  end

  def sendable?
    !blocked? && !opted_out?
  end

  def status_key
    return "blocked" if blocked?
    return "opted_out" if opted_out?
    return "opted_in" if opted_in?

    "seen"
  end

  def status_label
    case status_key
    when "blocked" then "Blocked"
    when "opted_out" then "STOP"
    when "opted_in" then "Opted in"
    else "Seen"
    end
  end

  def apply_tag_names!(raw)
    names = raw.to_s.split(",").map(&:strip).reject(&:blank?).uniq
    names.each do |name|
      tag = Tag.find_or_create_for!(project: project, name: name)
      contact_tags.find_or_create_by!(tag: tag) if tag
    end
  end

  def replace_tag_names!(raw)
    names = raw.to_s.split(",").map(&:strip).reject(&:blank?).uniq
    tags_to_keep = names.map { |name| Tag.find_or_create_for!(project: project, name: name) }.compact
    self.tags = tags_to_keep
  end

  def apply_attribute_pairs!(raw)
    parse_attribute_pairs(raw).each do |key, value|
      next if UserAttribute.reserved?(key)

      ContactAttributeDefinition.find_or_create_for!(project: project, key: key)
      record = contact_attributes.find_or_initialize_by(key: key)
      record.value = value
      record.save!
    end
  end

  def apply_attribute_values!(values)
    hash = values.respond_to?(:to_unsafe_h) ? values.to_unsafe_h : values.to_h
    hash.each do |key, value|
      definition = project.contact_attribute_definitions.where("LOWER(key) = ?", key.to_s.downcase).first
      next if definition.nil?

      record = contact_attributes.find_or_initialize_by(key: definition.key)
      record.value = value.to_s.strip.presence
      record.save!
    end
  end

  def attribute_value(key)
    case key.to_s.strip.downcase
    when "first_name" then first_name
    when "last_name" then last_name
    when "number", "phone", "phone_number" then phone_number
    when "name" then composed_name.presence || name
    else
      contact_attributes.find { |attribute| attribute.key.to_s.casecmp?(key.to_s) }&.value
    end
  end

  def add_to_list!(list)
    return if list.nil?

    list_members.find_or_create_by!(contact_list: list)
  end

  def self.source_options
    OPT_IN_SOURCES.map { |value, label| [ label, value ] }
  end

  private

  def normalize_person_names
    self.first_name = first_name.to_s.strip.presence
    self.last_name = last_name.to_s.strip.presence
    if first_name.blank? && last_name.blank? && name.present? && !first_name_changed? && !last_name_changed?
      parts = name.to_s.strip.split(/\s+/, 2)
      self.first_name = parts[0].presence
      self.last_name = parts[1].presence
    end
    self.name = composed_name
  end

  def default_source
    self.source = source.to_s.strip.presence || "manual_entry"
  end

  def phone_number_looks_valid
    return if phone_number.blank?
    return if PhoneNumbers.valid?(phone_number)

    errors.add(:phone_number, "is not a phone number with a country code")
  end

  def parse_attribute_pairs(raw)
    raw.to_s.split(/[\n,]/).filter_map do |pair|
      key, value = pair.split("=", 2).map { |part| part.to_s.strip }
      next if key.blank?

      [ key, value ]
    end
  end
end
