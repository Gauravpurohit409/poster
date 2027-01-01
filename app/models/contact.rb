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
    "inbound_message" => "Inbound reply"
  }.freeze

  SOURCES = OPT_IN_SOURCES.merge(DIRECTORY_SOURCES).freeze

  include ProjectScoped
  has_many :contact_tags, dependent: :destroy
  has_many :tags, through: :contact_tags
  has_many :list_members, dependent: :destroy
  has_many :contact_lists, through: :list_members
  has_many :contact_attributes, dependent: :destroy

  before_validation :normalize_phone_number
  before_validation :blank_name_to_nil
  before_validation :default_source

  validates :phone_number, presence: true, uniqueness: { scope: :project_id, message: "is already on this project" }
  validates :name, length: { maximum: 80 }, allow_blank: true
  validates :source, inclusion: { in: SOURCES.keys }
  validate :phone_number_looks_valid

  attr_accessor :tag_names, :list_id, :attribute_pairs, :require_opt_in_source

  def display_name
    name.presence || phone_number
  end

  def source_label
    SOURCES[source] || source.to_s.humanize
  end

  def blocked?
    blocked_at.present?
  end

  def consent_record
    return @consent_record if defined?(@consent_record)

    @consent_record = Consent.find_by(project_id: project_id, phone_number: phone_number)
  end

  def consent_record=(record)
    @consent_record = record
  end

  def opted_out?
    consent_record&.revoked_at.present? || MarketingSuppression.suppressed?(project: project, phone_number: phone_number)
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
    contact_attributes.find { |attribute| attribute.key.to_s.casecmp?(key.to_s) }&.value
  end

  def add_to_list!(list)
    return if list.nil?

    list_members.find_or_create_by!(contact_list: list)
  end

  def self.source_options
    OPT_IN_SOURCES.map { |value, label| [ label, value ] }
  end

  private

  def normalize_phone_number
    self.phone_number = PhoneNumbers.normalize(phone_number)
  end

  def blank_name_to_nil
    self.name = name.to_s.strip.presence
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
