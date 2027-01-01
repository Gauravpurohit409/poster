require "faraday"

module Meta
  # The Marketing API calls behind Click-to-WhatsApp ads. Only live ads
  # connections use it; demo workspaces get Ads::DemoClient, which has the same
  # methods and never reaches Meta. Errors are Meta::Client's.
  class MarketingClient
    # Marketing API throttling codes, which differ from the Cloud API ones.
    RATE_LIMIT_CODES = %w[4 17 613 80000 80003 80004 80014].freeze
    # The Insights action that counts WhatsApp conversations an ad started.
    CONVERSATION_ACTION = "onsite_conversion.messaging_conversation_started_7d".freeze
    ACCOUNT_FIELDS = "name,account_status,currency,timezone_name,funding_source,min_daily_budget,default_dsa_payor,default_dsa_beneficiary".freeze
    # Graph refuses a multi-id read with more ids than this.
    IDS_PER_READ = 50
    PREVIEW_HOSTS = %w[www.facebook.com business.facebook.com].freeze

    def initialize(access_token = nil)
      @access_token = access_token
    end

    # Facebook Login for Business hands the browser a one-time code.
    def exchange_code(code)
      token = get("oauth/access_token", client_id: AppConfig.app_id, client_secret: app_secret, code: code)["access_token"].to_s
      raise Meta::Client::Error, "Meta did not return a token" if token.blank?

      token
    end

    # Who the token belongs to and when it stops working.
    def token_details(token)
      data = get("debug_token", input_token: token, access_token: "#{AppConfig.app_id}|#{app_secret}")["data"].to_h
      expires_at = data["expires_at"].to_i
      { meta_user_id: data["user_id"].presence&.to_s, expires_at: (Time.zone.at(expires_at) if expires_at.positive?) }
    end

    def client_business_id
      get("me", fields: "client_business_id")["client_business_id"].presence
    rescue Meta::Client::Error
      nil
    end

    # Assets the client picked in Meta's signup, or everything the token can see
    # when the signup reported none.
    def ad_accounts(ids = [])
      if ids.any?
        ids.map { |id| account_option(get("act_#{id}", fields: "name"), id) }
      else
        get("me/adaccounts", fields: "name,account_id", limit: 100).fetch("data", []).map { |row| account_option(row, row["account_id"]) }
      end
    end

    def pages(ids = [])
      rows = if ids.any?
        ids.map { |id| get(id, fields: "name").merge("id" => id) }
      else
        get("me/accounts", fields: "id,name", limit: 100).fetch("data", [])
      end
      rows.map { |row| { "id" => row["id"].to_s, "name" => row["name"].to_s }.merge(instagram_for(row["id"])) }
    end

    def account_info(ad_account_id)
      data = get("act_#{ad_account_id}", fields: ACCOUNT_FIELDS)
      {
        ad_account_name: data["name"],
        account_status: data["account_status"]&.to_i,
        currency: data["currency"],
        timezone_name: data["timezone_name"],
        payment_method: data["funding_source"].present?,
        min_daily_budget: data["min_daily_budget"]&.to_i,
        dsa_payor: data["default_dsa_payor"],
        dsa_beneficiary: data["default_dsa_beneficiary"]
      }
    end

    def search_cities(country:, query:)
      data = get("search", type: "adgeolocation", location_types: [ "city" ].to_json, country_code: country, q: query, limit: 10)
      data.fetch("data", []).map do |row|
        { key: row["key"].to_s, name: [ row["name"], row["region"] ].compact_blank.join(", ") }
      end
    end

    def upload_image(ad_account_id, bytes)
      data = post("act_#{ad_account_id}/adimages", { bytes: Base64.strict_encode64(bytes) })
      hash = data.fetch("images", {}).values.first.to_h["hash"]
      raise Meta::Client::Error, "Meta did not return a hash for the image" if hash.blank?

      hash
    end

    def find_campaign(ad_account_id, name)
      filtering = [ { field: "name", operator: "CONTAIN", value: name } ].to_json
      named(get("act_#{ad_account_id}/campaigns", fields: "name", filtering: filtering), name)
    end

    def find_adset(campaign_id, name)
      named(get("#{campaign_id}/adsets", fields: "name", limit: 50), name)
    end

    def find_ad(adset_id, name)
      named(get("#{adset_id}/ads", fields: "name", limit: 50), name)
    end

    def create_campaign(ad_account_id, payload)
      create("act_#{ad_account_id}/campaigns", payload)
    end

    def create_adset(ad_account_id, payload)
      create("act_#{ad_account_id}/adsets", payload)
    end

    def create_creative(ad_account_id, payload)
      create("act_#{ad_account_id}/adcreatives", payload)
    end

    def create_ad(ad_account_id, payload)
      create("act_#{ad_account_id}/ads", payload)
    end

    def set_status(object_id, status)
      post(object_id, { status: status })
      true
    end

    def delete_object(object_id)
      interpret(request(:delete, object_id))
      true
    end

    # Meta answers with an iframe tag. Only its address is used, and only when it
    # points at Facebook, so nothing else Meta sends is rendered.
    def preview_src(creative_id, format)
      body = get("#{creative_id}/previews", ad_format: format).fetch("data", []).first.to_h["body"].to_s
      src = Nokogiri::HTML5.fragment(body).at_css("iframe")&.[]("src").to_s
      uri = URI.parse(src)
      src if uri.is_a?(URI::HTTPS) && PREVIEW_HOSTS.include?(uri.host)
    rescue URI::InvalidURIError
      nil
    end

    # { ad id => { effective_status:, feedback: [...] } }
    def ad_statuses(ad_ids)
      data = ad_ids.each_slice(IDS_PER_READ).reduce({}) do |rows, batch|
        rows.merge(get("", ids: batch.join(","), fields: "effective_status,ad_review_feedback,issues_info"))
      end
      ad_ids.filter_map do |id|
        row = data[id]
        [ id, { effective_status: row["effective_status"], feedback: feedback_from(row) } ] if row.is_a?(Hash)
      end.to_h
    end

    # Lifetime results per campaign, in one request per ad account.
    def campaign_insights(ad_account_id, campaign_ids)
      data = get(
        "act_#{ad_account_id}/insights",
        level: "campaign",
        fields: "campaign_id,impressions,reach,clicks,spend,actions",
        date_preset: "maximum",
        filtering: [ { field: "campaign.id", operator: "IN", value: campaign_ids } ].to_json,
        limit: 500
      )
      data.fetch("data", []).to_h do |row|
        conversations = Array(row["actions"]).find { |action| action["action_type"] == CONVERSATION_ACTION }
        [ row["campaign_id"].to_s, {
          impressions: row["impressions"].to_i,
          reach: row["reach"].to_i,
          clicks: row["clicks"].to_i,
          spend: BigDecimal(row["spend"].presence || "0"),
          conversations: conversations.to_h["value"].to_i
        } ]
      end
    end

    private

    def app_secret
      ENV["META_APP_SECRET"].to_s
    end

    def account_option(row, id)
      { "id" => id.to_s.delete_prefix("act_"), "name" => row["name"].presence || "Ad account #{id}" }
    end

    # A Page without a linked Instagram account, or a token that may not read it,
    # still makes a Facebook ad.
    def instagram_for(page_id)
      account = get(page_id, fields: "instagram_business_account{id,username}")["instagram_business_account"].to_h
      { "instagram_user_id" => account["id"].presence, "instagram_username" => account["username"].presence }.compact
    rescue Meta::Client::Error => error
      raise if error.token_problem? || error.is_a?(Meta::Client::RateLimitError)

      {}
    end

    def named(data, name)
      data.fetch("data", []).find { |row| row["name"] == name }&.fetch("id")
    end

    def create(path, payload)
      id = post(path, payload)["id"].to_s
      raise Meta::Client::Error, "Meta did not return an id" if id.blank?

      id
    end

    def feedback_from(row)
      review = row.dig("ad_review_feedback", "global").to_h.map { |title, detail| [ title, detail ].compact_blank.uniq.join(": ") }
      issues = Array(row["issues_info"]).map { |issue| issue["error_summary"].presence || issue["error_message"] }
      (review + issues).compact_blank.uniq
    end

    def get(path, params = {})
      interpret(request(:get, path, params: params))
    end

    def post(path, body)
      interpret(request(:post, path, body: body))
    end

    def request(method, path, params: nil, body: nil)
      connection.public_send(method, path) do |request|
        request.headers["Authorization"] = "Bearer #{@access_token}" if @access_token.present?
        request.params.update(params) if params
        request.body = body if body
      end
    rescue Faraday::Error => error
      raise Meta::Client::Error.new("Could not reach Meta (#{error.class.name.demodulize})")
    end

    def interpret(response)
      data = response.body
      data = parse(data) if data.is_a?(String)
      unless data.is_a?(Hash)
        raise Meta::Client::Error, "Meta returned a response Poster could not read (HTTP #{response.status})"
      end
      return data if response.success? && data["error"].blank? && data["success"] != false

      failure = Meta::Client::Error.from_graph(data, fallback: "Meta rejected the request (HTTP #{response.status})")
      if RATE_LIMIT_CODES.include?(failure.code.to_s)
        raise Meta::Client::RateLimitError.new(failure.message, code: failure.code, subcode: failure.subcode, fbtrace_id: failure.fbtrace_id, body: data)
      end

      raise failure
    end

    def parse(body)
      JSON.parse(body)
    rescue JSON::ParserError
      nil
    end

    def connection
      @connection ||= Faraday.new(url: "https://graph.facebook.com/#{Meta::Client::GRAPH_VERSION}") do |builder|
        builder.request :json
        builder.response :json, content_type: /\bjson$/
        builder.options.timeout = 20
        builder.options.open_timeout = 8
      end
    end
  end
end
