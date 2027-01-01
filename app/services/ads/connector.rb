module Ads
  # Connects, refreshes and disconnects a project's ads connection.
  #
  # The live connect assumes little about which Facebook Login for Business
  # configuration META_ADS_CONFIG_ID names. Embedded Signup's Click-to-WhatsApp
  # product reports the chosen ad account and Page in the browser; a plain
  # configuration reports nothing, and the assets are then read with the token.
  class Connector
    class Failure < StandardError; end

    ID_PATTERN = /\A\d{1,32}\z/

    attr_reader :project, :user

    def initialize(project:, user: nil)
      @project = project
      @user = user
    end

    def connection
      project.ads_connection
    end

    def connect_demo
      raise Failure, "This workspace is live. Connect a real ad account." unless Access.demo_mode?(project)
      raise Failure, "Disconnect the real ad account before adding a demo one." if connection && !connection.demo?

      record = connection || project.build_ads_connection
      record.update!(
        demo: true,
        status: "connected",
        connected_by: user,
        terms_accepted_at: Time.current,
        terms_accepted_by: user,
        ad_account_id: "demo",
        page_id: "demo_page",
        page_name: "#{project.name} (demo Page)",
        instagram_user_id: "demo_instagram",
        instagram_username: project.name.parameterize(separator: "_").presence || "demo",
        checked_at: Time.current,
        **DemoClient::ACCOUNT
      )
      record
    end

    # Trades the one-time code for a token and lists what it can reach. Connects
    # straight away when there is nothing to choose between.
    def start_live(code:, ad_account_ids: [], page_ids: [], phone_number_id: nil)
      ensure_live_allowed!
      ensure_same_number!(phone_number_id)
      raise Failure, "Meta did not return a signup code. Try again." unless code.to_s.match?(Meta::EmbeddedSignup::CODE_PATTERN)

      client = Meta::MarketingClient.new
      token = client.exchange_code(code.to_s)
      details = client.token_details(token)
      client = Meta::MarketingClient.new(token)
      ad_accounts = client.ad_accounts(ids(ad_account_ids))
      pages = client.pages(ids(page_ids))
      raise Failure, "Meta did not share an ad account. Connect again and select one." if ad_accounts.empty?
      raise Failure, "Meta did not share a Facebook Page. Connect again and select one." if pages.empty?

      record = replace_demo_connection
      # connected_by changes only once this token replaces the saved one.
      record.update!(
        terms_accepted_at: Time.current,
        terms_accepted_by: user,
        pending_access_token: token,
        pending: {
          "ad_accounts" => ad_accounts,
          "pages" => pages,
          "meta_user_id" => details[:meta_user_id],
          "connected_by_id" => user.id,
          "client_business_id" => client.client_business_id,
          "token_expires_at" => details[:expires_at]&.iso8601
        }
      )
      finalize(ad_account_id: ad_accounts.first["id"], page_id: pages.first["id"]) if ad_accounts.one? && pages.one?
      record
    rescue Meta::Client::Error => error
      raise Failure, "Meta did not connect ads: #{error.display_message}"
    end

    def finalize(ad_account_id:, page_id:)
      ensure_live_allowed!
      record = connection
      raise Failure, "Connect with Meta first." unless record&.choosing_assets?

      pending = record.pending
      ad_account = pending["ad_accounts"].find { |row| row["id"] == ad_account_id.to_s }
      page = pending["pages"].find { |row| row["id"] == page_id.to_s }
      raise Failure, "Pick an ad account and a Page from the list." unless ad_account && page

      info = Meta::MarketingClient.new(record.pending_access_token).account_info(ad_account["id"])
      old_account_id = record.ad_account_id
      # The refusal is raised outside, so the pause results are not rolled back.
      switched = AdsConnection.locked_for(project) do
        next false unless clear_to_switch?(record, ad_account["id"])

        record.update!(
          status: "connected",
          access_token: record.pending_access_token,
          connected_by_id: pending["connected_by_id"],
          token_expires_at: pending["token_expires_at"],
          meta_user_id: pending["meta_user_id"],
          client_business_id: pending["client_business_id"],
          ad_account_id: ad_account["id"],
          page_id: page["id"],
          page_name: page["name"],
          instagram_user_id: page["instagram_user_id"],
          instagram_username: page["instagram_username"],
          pending_access_token: nil,
          pending: {},
          checked_at: Time.current,
          throttled_until: nil,
          **info
        )
        true
      end
      unless switched
        raise Failure, "Poster could not pause the ads running on ad account #{old_account_id}. Pause them in Ads Manager, then switch accounts."
      end

      record
    rescue Meta::Client::Error => error
      raise Failure, "Meta did not connect ads: #{error.display_message}"
    end

    # Re-reads the ad account, so a fixed payment method or status shows up.
    def refresh
      record = connection
      return record unless record&.connected? && !record.needs_reconnect?

      record.update!(checked_at: Time.current, **Ads.client_for(record).account_info(record.ad_account_id))
      record
    rescue Meta::Client::Error => error
      record.note_error!(error)
      raise Failure, "Could not check the ad account: #{error.display_message}"
    end

    # Removes the saved token. Ads are paused first; when that fails the token is
    # kept unless the client chooses to pause them in Ads Manager instead.
    def disconnect(force: false)
      result = AdsConnection.locked_for(project) do
        PauseAll.call(project).tap do |paused|
          connection&.destroy! if force || paused.retryable(connection).empty?
        end
      end
      project.association(:ads_connection).reset
      result
    end

    private

    def ensure_live_allowed!
      reason = Access.live_block_reason(project)
      raise Failure, reason if reason
    end

    def ensure_same_number!(phone_number_id)
      return if phone_number_id.blank? || phone_number_id.to_s == project.whatsapp_account.phone_number_id

      raise Failure, "Meta's signup used a different WhatsApp number from this workspace. Connect again and choose #{project.whatsapp_account.display_phone.presence || "the connected number"}."
    end

    def ids(values)
      Array(values).flat_map { |value| value.to_s.split(",") }.map(&:strip).grep(ID_PATTERN).uniq.first(50)
    end

    def replace_demo_connection
      if connection&.demo?
        connection.destroy!
        project.association(:ads_connection).reset
      end
      connection || project.build_ads_connection
    end

    def clear_to_switch?(record, new_ad_account_id)
      return true if record.ad_account_id.blank? || record.ad_account_id == new_ad_account_id

      PauseAll.call(project).retryable(record).empty?
    end
  end
end
