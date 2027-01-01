module Ads
  # The four objects behind one ad, in the shapes Meta's Click-to-WhatsApp guide
  # asks for. Everything is created paused.
  # https://developers.facebook.com/documentation/ads-commerce/marketing-api/ad-creative/messaging-ads/click-to-whatsapp
  module Payloads
    OBJECTIVE = "OUTCOME_ENGAGEMENT".freeze
    DESTINATION = "WHATSAPP".freeze
    OPTIMIZATION_GOAL = "CONVERSATIONS".freeze
    BILLING_EVENT = "IMPRESSIONS".freeze
    BID_STRATEGY = "LOWEST_COST_WITHOUT_CAP".freeze
    WHATSAPP_LINK = "https://api.whatsapp.com/send".freeze

    module_function

    def campaign(ad)
      payload = {
        name: ad.meta_name,
        objective: OBJECTIVE,
        buying_type: "AUCTION",
        status: "PAUSED",
        special_ad_categories: [],
        is_adset_budget_sharing_enabled: false
      }
      return payload unless TargetingRules.restricted?(ad.special_ad_category)

      payload.merge(special_ad_categories: [ ad.special_ad_category ], special_ad_category_country: [ ad.country ])
    end

    def ad_set(ad, campaign_id:)
      {
        name: ad.meta_name,
        campaign_id: campaign_id,
        status: "PAUSED",
        destination_type: DESTINATION,
        optimization_goal: OPTIMIZATION_GOAL,
        billing_event: BILLING_EVENT,
        bid_strategy: BID_STRATEGY,
        daily_budget: ad.daily_budget_minor,
        end_time: ad.end_at.in_time_zone(ad.timezone_name).iso8601,
        promoted_object: { page_id: ad.page_id, whatsapp_phone_number: ad.whatsapp_number },
        targeting: targeting(ad),
        dsa_payor: ad.dsa_payor.presence,
        dsa_beneficiary: ad.dsa_beneficiary.presence
      }.compact
    end

    def targeting(ad)
      locations = if ad.city_targeted?
        { cities: [ { key: ad.city_key, radius: ad.radius_km, distance_unit: "kilometer" } ] }
      else
        { countries: [ ad.country ] }
      end
      gender = TargetingRules::GENDER_CODES[ad.gender]
      {
        geo_locations: locations,
        age_min: ad.age_min,
        age_max: ad.age_max,
        genders: (gender && [ gender ]),
        # Explicit, because Meta otherwise treats the age and place as suggestions.
        targeting_automation: { advantage_audience: 0 }
      }.compact
    end

    def creative(ad)
      {
        name: ad.meta_name,
        object_story_spec: {
          page_id: ad.page_id,
          instagram_user_id: ad.instagram_user_id.presence,
          link_data: {
            image_hash: ad.image_hash,
            link: WHATSAPP_LINK,
            message: ad.primary_text,
            name: ad.headline,
            call_to_action: { type: "WHATSAPP_MESSAGE", value: { app_destination: DESTINATION } },
            page_welcome_message: welcome_message(ad).to_json
          }
        }.compact
      }
    end

    def welcome_message(ad)
      {
        type: "VISUAL_EDITOR",
        version: 2,
        landing_screen_type: "welcome_message",
        media_type: "text",
        text_format: {
          customer_action_type: "autofill_message",
          message: { autofill_message: { content: ad.prefilled_message }, text: ad.greeting }
        }
      }
    end

    def ad(ad, ad_set_id:, creative_id:)
      { name: ad.meta_name, adset_id: ad_set_id, creative: { creative_id: creative_id }, status: "PAUSED" }
    end
  end
end
