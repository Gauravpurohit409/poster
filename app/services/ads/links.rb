module Ads
  module Links
    SELF_SERVE_AD_TERMS = "https://www.facebook.com/legal/self_service_ads_terms".freeze
    COMMERCIAL_TERMS = "https://www.facebook.com/legal/commercial_terms".freeze
    ADVERTISING_STANDARDS = "https://transparency.meta.com/policies/ad-standards".freeze

    module_function

    def ads_manager(ad_account_id = nil, campaign_id: nil)
      base = "https://adsmanager.facebook.com/adsmanager/manage/campaigns"
      query = { act: ad_account_id.presence, selected_campaign_ids: campaign_id.presence }.compact
      query.any? ? "#{base}?#{query.to_query}" : base
    end
  end
end
