class WhatsappProfile < ApplicationRecord
  VERTICALS = {
    "ALCOHOL" => "Alcoholic Beverages",
    "APPAREL" => "Clothing and Apparel",
    "AUTO" => "Automotive",
    "BEAUTY" => "Beauty, Spa, and Salon",
    "EDU" => "Education",
    "ENTERTAIN" => "Entertainment",
    "EVENT_PLAN" => "Event Planning and Service",
    "FINANCE" => "Finance and Banking",
    "GOVT" => "Public Service",
    "GROCERY" => "Food and Grocery",
    "HEALTH" => "Medical and Health",
    "HOTEL" => "Hotel and Lodging",
    "NONPROFIT" => "Non-profit",
    "ONLINE_GAMBLING" => "Online Gambling and Gaming",
    "OTC_DRUGS" => "Over-the-Counter Drugs",
    "OTHER" => "Other",
    "PHYSICAL_GAMBLING" => "Non-Online Gambling and Gaming",
    "PROF_SERVICES" => "Professional Services",
    "RESTAURANT" => "Restaurant",
    "RETAIL" => "Shopping and Retail",
    "TRAVEL" => "Travel and Transportation"
  }.freeze

  PROFILE_FIELDS = %w[about address description email websites vertical].freeze
  PICTURE_TYPES = %w[image/jpeg image/png].freeze
  PICTURE_MAX_BYTES = 5.megabytes

  belongs_to :whatsapp_account
  has_one_attached :profile_picture

  def vertical_label
    VERTICALS[vertical.to_s].presence || vertical.presence
  end

  def official?
    oba_status.to_s.upcase == "APPROVED"
  end

  def name_pending?
    %w[PENDING PENDING_REVIEW].include?(new_name_status.to_s.upcase) ||
      %w[PENDING PENDING_REVIEW].include?(name_status.to_s.upcase)
  end

  def name_rejected?
    %w[DECLINED REJECTED].include?(new_name_status.to_s.upcase) ||
      (name_rejection_reason.present? && %w[DECLINED REJECTED].include?(name_status.to_s.upcase))
  end

  def shown_display_name
    display_name.presence || whatsapp_account.business_name.presence || whatsapp_account.project&.name.presence || whatsapp_account.user.company.presence || "Business"
  end

  def picture_src
    if profile_picture.attached? && profile_picture.blob.persisted?
      Rails.application.routes.url_helpers.rails_storage_proxy_path(profile_picture, only_path: true)
    else
      profile_picture_url.presence
    end
  end

  def username_visible?
    username.present? && username_status.to_s == "approved"
  end

  def self.ensure_for(account)
    account.whatsapp_profile || account.create_whatsapp_profile!(demo_defaults(account))
  end

  def self.demo_defaults(account)
    name = account.business_name.presence || account.project&.name.presence || account.user.company.presence || account.user.name
    {
      about: "Fresh groceries, packed for pickup.",
      address: "12 Park Street, Kolkata",
      description: "#{name} packs daily groceries for neighbourhood pickup.",
      email: "hello@northwind.example",
      websites: [ "https://northwind.example" ],
      vertical: "GROCERY",
      display_name: name,
      name_status: "APPROVED",
      username: "northwind.grocery",
      username_status: "approved",
      username_suggestions: [ "northwind", "northwind.store" ],
      oba_status: "NOT_STARTED",
      oba_status_message: "This number is not an Official Business Account yet."
    }
  end
end
