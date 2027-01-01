module Ads
  # The location, category and regional rules Poster enforces before it sends
  # anything to Meta. Meta enforces them too, but only after a campaign exists.
  module TargetingRules
    CATEGORIES = {
      "NONE" => "None of these",
      "HOUSING" => "Housing",
      "EMPLOYMENT" => "Employment",
      "FINANCIAL_PRODUCTS_SERVICES" => "Financial products and services"
    }.freeze
    GENDERS = { "all" => "All", "men" => "Men", "women" => "Women" }.freeze
    GENDER_CODES = { "men" => 1, "women" => 2 }.freeze
    AGE_RANGE = (18..65)
    RADIUS_KM = (17..80)
    SPECIAL_CATEGORY_MIN_RADIUS_KM = 25
    MAX_DAYS = 90

    COUNTRIES = {
      "AE" => "United Arab Emirates", "AR" => "Argentina", "AT" => "Austria", "AU" => "Australia", "BD" => "Bangladesh",
      "BE" => "Belgium", "BG" => "Bulgaria", "BH" => "Bahrain", "BR" => "Brazil", "CA" => "Canada", "CH" => "Switzerland",
      "CL" => "Chile", "CO" => "Colombia", "CR" => "Costa Rica", "CY" => "Cyprus", "CZ" => "Czechia", "DE" => "Germany",
      "DK" => "Denmark", "DO" => "Dominican Republic", "DZ" => "Algeria", "EC" => "Ecuador", "EE" => "Estonia", "EG" => "Egypt",
      "ES" => "Spain", "ET" => "Ethiopia", "FI" => "Finland", "FR" => "France", "GB" => "United Kingdom", "GF" => "French Guiana",
      "GH" => "Ghana", "GP" => "Guadeloupe", "GR" => "Greece", "GT" => "Guatemala", "HK" => "Hong Kong", "HN" => "Honduras",
      "HR" => "Croatia", "HU" => "Hungary", "ID" => "Indonesia", "IE" => "Ireland", "IL" => "Israel", "IN" => "India",
      "IQ" => "Iraq", "IS" => "Iceland", "IT" => "Italy", "JM" => "Jamaica", "JO" => "Jordan", "JP" => "Japan", "KE" => "Kenya",
      "KR" => "South Korea", "KW" => "Kuwait", "LB" => "Lebanon", "LI" => "Liechtenstein", "LK" => "Sri Lanka",
      "LT" => "Lithuania", "LU" => "Luxembourg", "LV" => "Latvia", "MA" => "Morocco", "MQ" => "Martinique", "MT" => "Malta",
      "MU" => "Mauritius", "MV" => "Maldives", "MX" => "Mexico", "MY" => "Malaysia", "NG" => "Nigeria", "NL" => "Netherlands",
      "NO" => "Norway", "NP" => "Nepal", "NZ" => "New Zealand", "OM" => "Oman", "PA" => "Panama", "PE" => "Peru",
      "PH" => "Philippines", "PK" => "Pakistan", "PL" => "Poland", "PR" => "Puerto Rico", "PT" => "Portugal", "PY" => "Paraguay",
      "QA" => "Qatar", "RE" => "Réunion", "RO" => "Romania", "RS" => "Serbia", "SA" => "Saudi Arabia", "SE" => "Sweden",
      "SG" => "Singapore", "SI" => "Slovenia", "SK" => "Slovakia", "TH" => "Thailand", "TN" => "Tunisia", "TR" => "Turkey",
      "TW" => "Taiwan", "TZ" => "Tanzania", "UA" => "Ukraine", "UG" => "Uganda", "US" => "United States", "UY" => "Uruguay",
      "VN" => "Vietnam", "YT" => "Mayotte", "ZA" => "South Africa"
    }.freeze

    # The EU and its associated territories, where Meta requires the payer and beneficiary.
    EU = %w[AT BE BG CY CZ DE DK EE ES FI FR GR HR HU IE IT LT LU LV MT NL PL PT RO SE SI SK GF GP MQ RE YT].freeze

    module_function

    def country_options
      COUNTRIES.map { |code, name| [ name, code ] }.sort_by(&:first)
    end

    def dsa_required?(country)
      EU.include?(country.to_s)
    end

    # Countries where Meta needs an advertiser identity that it verifies itself
    # and Poster cannot collect. Returns the reason, or nil when allowed.
    def blocked_reason(country:, category:)
      case country.to_s
      when "SG", "TW"
        "Ads shown in #{COUNTRIES[country]} need a verified advertiser identity that Poster does not support. Run them in Ads Manager."
      when "IN", "AU"
        if category == "FINANCIAL_PRODUCTS_SERVICES"
          "Financial and securities ads shown in #{COUNTRIES[country]} need a verified identity that Poster does not support. Run them in Ads Manager."
        end
      end
    end

    def restricted?(category)
      category.present? && category != "NONE"
    end

    def radius_range(category)
      restricted?(category) ? (SPECIAL_CATEGORY_MIN_RADIUS_KM..RADIUS_KM.max) : RADIUS_KM
    end
  end
end
