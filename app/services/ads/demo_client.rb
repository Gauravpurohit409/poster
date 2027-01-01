module Ads
  # Stands in for Meta::MarketingClient in demo workspaces. It makes no requests:
  # ids are made up, review passes a few seconds after publish, and the results
  # are invented from the time since publish.
  class DemoClient
    REJECT_WORDS = /legal action|scam|you have won|guaranteed returns/i

    CITIES = {
      "IN" => [ "Kolkata, West Bengal", "Mumbai, Maharashtra", "Delhi", "Bengaluru, Karnataka", "Pune, Maharashtra" ],
      "AE" => [ "Dubai", "Abu Dhabi", "Sharjah" ],
      "GB" => [ "London, England", "Manchester, England" ],
      "US" => [ "New York, New York", "Austin, Texas", "Chicago, Illinois" ],
      "DE" => [ "Berlin", "Munich, Bavaria" ],
      "FR" => [ "Paris, Île-de-France", "Lyon" ]
    }.freeze

    ACCOUNT = {
      ad_account_name: "Demo ad account",
      account_status: 1,
      currency: "INR",
      timezone_name: "Asia/Kolkata",
      payment_method: true,
      min_daily_budget: 9_000,
      dsa_payor: nil,
      dsa_beneficiary: nil
    }.freeze

    def account_info(_ad_account_id)
      ACCOUNT.dup
    end

    def search_cities(country:, query:)
      CITIES.fetch(country.to_s, [])
        .select { |name| name.downcase.include?(query.to_s.strip.downcase) }
        .map { |name| { key: "demo-#{name.parameterize}", name: name } }
    end

    def upload_image(_ad_account_id, _bytes)
      demo_id("image")
    end

    def find_campaign(*) = nil
    def find_adset(*) = nil
    def find_ad(*) = nil

    def create_campaign(*) = demo_id("campaign")
    def create_adset(*) = demo_id("adset")
    def create_creative(*) = demo_id("creative")
    def create_ad(*) = demo_id("ad")

    def set_status(*) = true
    def delete_object(*) = true
    def preview_src(*) = nil

    def ad_statuses(ad_ids)
      Ad.where(demo: true, meta_ad_id: ad_ids).to_h do |ad|
        [ ad.meta_ad_id, { effective_status: status_for(ad), feedback: feedback_for(ad) } ]
      end
    end

    def campaign_insights(_ad_account_id, campaign_ids)
      Ad.where(demo: true, meta_campaign_id: campaign_ids).to_h do |ad|
        [ ad.meta_campaign_id, results_for(ad) ]
      end
    end

    def status_for(ad)
      return "CAMPAIGN_PAUSED" if ad.state == "paused"
      return "PAUSED" unless ad.published_at
      return "DISAPPROVED" if rejected?(ad)

      "ACTIVE"
    end

    def feedback_for(ad)
      return [] unless ad.published_at && rejected?(ad)

      [ "Unacceptable content: this demo review rejects threats and scam wording." ]
    end

    private

    def demo_id(kind)
      "demo_#{kind}_#{SecureRandom.hex(8)}"
    end

    def rejected?(ad)
      "#{ad.headline} #{ad.primary_text}".match?(REJECT_WORDS)
    end

    def results_for(ad)
      return empty_results if ad.published_at.nil? || rejected?(ad)

      stopped_at = ad.state == "paused" ? ad.paused_at : Time.current
      minutes = (((stopped_at || Time.current) - ad.published_at) / 60).floor.clamp(0, 600)
      impressions = 240 + (minutes * 17) + (ad.id % 40)
      clicks = (impressions * 0.023).round
      budget = ad.daily_budget
      {
        impressions: impressions,
        reach: (impressions * 0.81).round,
        clicks: clicks,
        conversations: (clicks * 0.4).round,
        spend: [ budget * impressions / 9_000, budget ].min.round(2)
      }
    end

    def empty_results
      { impressions: 0, reach: 0, clicks: 0, conversations: 0, spend: BigDecimal("0") }
    end
  end
end
