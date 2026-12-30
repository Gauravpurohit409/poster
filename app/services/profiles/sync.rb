module Profiles
  class Sync
    Result = Struct.new(:profile, :notices, keyword_init: true)

    def self.call(account)
      new(account).call
    end

    def initialize(account)
      @account = account
      @client = Meta::Client.new(account)
      @notices = []
    end

    def call
      profile = WhatsappProfile.ensure_for(@account)
      apply_business_profile(profile)
      apply_display_name(profile)
      apply_username(profile)
      apply_oba(profile)
      profile.update!(synced_at: Time.current)
      Result.new(profile: profile.reload, notices: @notices)
    end

    private

    def apply_business_profile(profile)
      data = Array(@client.business_profile["data"]).first || {}
      profile.update!(
        about: data["about"],
        address: data["address"],
        description: data["description"],
        email: data["email"],
        websites: Array(data["websites"]),
        vertical: data["vertical"],
        profile_picture_url: data["profile_picture_url"]
      )
    rescue Meta::Client::Error => error
      handle_token(error)
      @notices << "Could not load the business profile: #{friendly(error)}"
    end

    def apply_display_name(profile)
      data = @client.display_name_status
      profile.update!(
        display_name: data["verified_name"].presence || profile.display_name,
        name_status: data["name_status"].presence || profile.name_status,
        new_display_name: data["new_display_name"],
        new_name_status: data["new_name_status"]
      )
    rescue Meta::Client::Error => error
      handle_token(error)
      @notices << "Could not load the display name: #{friendly(error)}"
    end

    def apply_username(profile)
      data = @client.username
      suggestions = suggestion_list
      profile.update!(
        username: data["username"],
        username_status: data["status"],
        username_suggestions: suggestions
      )
    rescue Meta::Client::Error => error
      handle_token(error)
      @notices << "Username details are unavailable: #{friendly(error)}"
    end

    def apply_oba(profile)
      data = @client.official_business_account
      nested = data["official_business_account"].is_a?(Hash) ? data["official_business_account"] : data
      profile.update!(
        oba_status: nested["oba_status"].presence || data["oba_status"],
        oba_status_message: nested["status_message"].presence || data["status_message"]
      )
    rescue Meta::Client::Error => error
      handle_token(error)
      @notices << "Official Business Account status is unavailable: #{friendly(error)}"
    end

    def suggestion_list
      payload = @client.username_suggestions
      Array(payload["data"]).flat_map { |row| Array(row["username_suggestions"]) }.map(&:to_s).reject(&:blank?)
    rescue Meta::Client::Error
      Array(@account.whatsapp_profile&.username_suggestions)
    end

    def handle_token(error)
      @account.update!(reconnect_required: true) if error.token_problem?
    end

    def friendly(error)
      return "#{error.display_message}. Meta rejected the saved access token. Reconnect under WhatsApp." if error.token_problem?

      error.display_message
    end
  end
end
