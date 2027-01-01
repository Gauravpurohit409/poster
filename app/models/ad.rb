class Ad < ApplicationRecord
  STATES = %w[creating create_failed ready publishing published paused].freeze
  # Meta can still deliver an object in any of these without another publish.
  DELIVERING_STATUSES = %w[ACTIVE PENDING_REVIEW IN_PROCESS PREAPPROVED PENDING_BILLING_INFO WITH_ISSUES].freeze
  STALE_CREATE = 5.minutes

  belongs_to :project
  belongs_to :user, optional: true

  has_one_attached :image

  # The budget as typed, in major currency units.
  attribute :daily_budget_input, :string

  normalizes :name, :headline, :greeting, :prefilled_message, :dsa_payor, :dsa_beneficiary, with: ->(value) { value.strip }
  normalizes :city_key, :city_name, with: ->(value) { value.strip.presence }

  before_validation :assign_ref, :assign_budget, :assign_end_at, on: :create

  validates :state, inclusion: { in: STATES }
  validates :name, presence: true, length: { maximum: 80 }
  validates :headline, presence: true, length: { maximum: 40 }
  validates :primary_text, presence: true, length: { maximum: 500 }
  validates :greeting, presence: true, length: { maximum: 300 }
  validates :prefilled_message, presence: true, length: { maximum: 140 }
  validates :special_ad_category, inclusion: { in: Ads::TargetingRules::CATEGORIES.keys }
  validates :country, inclusion: { in: Ads::TargetingRules::COUNTRIES.keys, message: "must be chosen from the list" }
  validates :gender, inclusion: { in: Ads::TargetingRules::GENDERS.keys }
  validate :image_acceptable, on: :create
  validate :targeting_allowed, on: :create
  validate :budget_allowed, on: :create
  validate :schedule_allowed, on: :create

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  scope :may_be_spending, lambda {
    where(state: %w[publishing published]).or(where(effective_status: DELIVERING_STATUSES)).where("end_at > ?", Time.current)
  }

  FIELD_NAMES = {
    "daily_budget_input" => "Daily budget", "dsa_payor" => "Payer", "dsa_beneficiary" => "Beneficiary", "city_name" => "City"
  }.freeze

  def self.human_attribute_name(attribute, options = {})
    FIELD_NAMES.fetch(attribute.to_s) { super }
  end

  def daily_budget
    Ads::Money.to_major(daily_budget_minor, currency)
  end

  # The days the ad can still run, counting today, in the ad account's timezone.
  def days_remaining(from: Time.current)
    [ (end_date - from.in_time_zone(timezone_name).to_date).to_i + 1, 0 ].max
  end

  def estimated_total
    daily_budget * days_remaining
  end

  def ended?
    end_at <= Time.current
  end

  def publishable?
    %w[ready paused].include?(state) && !ended?
  end

  def pausable?
    %w[publishing published].include?(state) || DELIVERING_STATUSES.include?(effective_status)
  end

  # A published ad is kept so its results and settings stay on record.
  def discardable?
    published_at.nil? && (%w[create_failed ready].include?(state) || stale_create?)
  end

  def stale_create?
    state == "creating" && (claimed_at || created_at) < STALE_CREATE.ago
  end

  def resumable?
    state == "create_failed" || stale_create?
  end

  def manageable_with?(connection)
    connection.present? && connection.usable? && connection.demo? == demo? && connection.ad_account_id == ad_account_id
  end

  def meta_name
    "#{name} · poster-#{ref}"
  end

  def city_targeted?
    city_key.present?
  end

  def location_label
    country_name = Ads::TargetingRules::COUNTRIES.fetch(country, country)
    city_targeted? ? "#{city_name}, #{country_name} (within #{radius_km} km)" : country_name
  end

  def audience_label
    ages = age_max >= 65 ? "#{age_min}–65+" : "#{age_min}–#{age_max}"
    "#{ages}, #{Ads::TargetingRules::GENDERS.fetch(gender, gender).downcase}"
  end

  def status_label
    case state
    when "creating" then stale_create? ? "Setup interrupted" : "Setting up"
    when "create_failed" then "Setup failed"
    when "ready" then DELIVERING_STATUSES.include?(effective_status) ? delivery_label : "Ready to publish"
    when "publishing" then "Publishing"
    when "paused" then DELIVERING_STATUSES.include?(effective_status) ? delivery_label : "Paused"
    else delivery_label
    end
  end

  def cost_per_conversation
    spend / conversations if conversations.positive?
  end

  def ads_manager_url
    Ads::Links.ads_manager(ad_account_id, campaign_id: meta_campaign_id)
  end

  private

  def delivery_label
    return "Ended" if ended?

    {
      "ACTIVE" => "Active",
      "PENDING_REVIEW" => "In review",
      "IN_PROCESS" => "Processing",
      "PREAPPROVED" => "Approved, waiting",
      "DISAPPROVED" => "Rejected",
      "WITH_ISSUES" => "Has issues",
      "PENDING_BILLING_INFO" => "Billing problem",
      "PAUSED" => "Paused in Ads Manager",
      "CAMPAIGN_PAUSED" => "Paused in Ads Manager",
      "ADSET_PAUSED" => "Paused in Ads Manager",
      "ARCHIVED" => "Removed in Ads Manager",
      "DELETED" => "Removed in Ads Manager"
    }.fetch(effective_status, "Publish not confirmed")
  end

  def assign_ref
    self.ref ||= SecureRandom.hex(6)
  end

  def assign_budget
    return if daily_budget_input.nil? || !Ads::Money.supported?(currency)

    self.daily_budget_minor = Ads::Money.to_minor(daily_budget_input, currency)
  end

  # Runs until the end of the chosen day where the ad account keeps time.
  def assign_end_at
    return if end_date.blank?

    zone = ActiveSupport::TimeZone[timezone_name.to_s] || Time.zone
    self.end_at = zone.local(end_date.year, end_date.month, end_date.day, 23, 59)
  end

  def budget_allowed
    return errors.add(:base, "This ad account's currency is not supported") unless Ads::Money.supported?(currency)
    return errors.add(:daily_budget_input, "must be an amount in #{currency}, with a dot for any decimals") unless daily_budget_minor.to_i.positive?

    minimum = project&.ads_connection&.min_daily_budget.to_i
    return if daily_budget_minor >= minimum

    errors.add(:daily_budget_input, "must be at least #{Ads::Money.format_minor(minimum, currency)}, this ad account's minimum")
  end

  def schedule_allowed
    return errors.add(:end_date, "is required") if end_date.blank?

    today = Time.current.in_time_zone(timezone_name.presence || Time.zone.name).to_date
    return if end_date > today && end_date <= today + Ads::TargetingRules::MAX_DAYS

    errors.add(:end_date, "must be between tomorrow and #{Ads::TargetingRules::MAX_DAYS} days from now")
  end

  def image_acceptable
    if !image.attached?
      errors.add(:image, "is required")
    else
      MediaRules.blob_errors("IMAGE", image.blob).each { |message| errors.add(:image, message.sub("templates", "ads")) }
    end
  end

  def targeting_allowed
    reason = Ads::TargetingRules.blocked_reason(country: country, category: special_ad_category)
    errors.add(:base, reason) if reason

    if city_name.present? && city_key.blank?
      errors.add(:city_name, "must be picked from the list, or left empty")
    end
    if city_targeted?
      range = Ads::TargetingRules.radius_range(special_ad_category)
      errors.add(:radius_km, "must be between #{range.min} and #{range.max} km") unless range.cover?(radius_km.to_i)
    end

    ages = Ads::TargetingRules::AGE_RANGE
    unless ages.cover?(age_min.to_i) && ages.cover?(age_max.to_i) && age_min.to_i <= age_max.to_i
      errors.add(:base, "Ages must run from #{ages.min} to #{ages.max}, youngest first")
    end
    if Ads::TargetingRules.restricted?(special_ad_category) && (age_min != ages.min || age_max != ages.max || gender != "all")
      errors.add(:base, "Meta does not allow age or gender targeting for #{Ads::TargetingRules::CATEGORIES[special_ad_category].to_s.downcase} ads")
    end

    return unless Ads::TargetingRules.dsa_required?(country)

    errors.add(:dsa_payor, "is required for ads shown in the EU") if dsa_payor.blank?
    errors.add(:dsa_beneficiary, "is required for ads shown in the EU") if dsa_beneficiary.blank?
  end
end
