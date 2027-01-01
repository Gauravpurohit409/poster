module Ads
  # Builds an ad from the form and creates its Meta objects. Each Meta id is
  # saved as it arrives, and a later attempt looks for an object by name before
  # creating it again, so a lost response never turns into a second campaign.
  class Creator
    class Failure < StandardError; end
    class Superseded < StandardError; end
    # Raised for the WhatsApp token, whose errors say nothing about the ads one.
    class NumberUnavailable < StandardError; end

    def initialize(ad)
      @ad = ad
    end

    # Runs in the web request: the background worker cannot read uploaded files,
    # so the image goes to Meta here and only its hash is used afterwards.
    def submit(image_bytes)
      return false unless @ad.valid?

      connection = @ad.project.ads_connection
      reason = Access.run_block_reason(@ad.project, connection) || connection.readiness_issues.first
      if reason
        @ad.errors.add(:base, reason)
        return false
      end

      @ad.image_hash = Ads.client_for(connection).upload_image(connection.ad_account_id, image_bytes)
      @ad.claimed_at = Time.current
      @ad.save!
      CreateAdJob.perform_later(@ad.id, @ad.create_attempt)
      true
    rescue Meta::Client::Error => error
      connection.note_error!(error)
      @ad.errors.add(:base, "Meta did not accept the image: #{error.display_message}")
      false
    end

    def resume
      @ad.with_lock do
        raise Failure, "This ad is not waiting to be set up again." unless @ad.resumable?

        @ad.update!(state: "creating", create_attempt: @ad.create_attempt + 1, claimed_at: Time.current, last_error: nil)
      end
      CreateAdJob.perform_later(@ad.id, @ad.create_attempt)
    end

    def run(attempt)
      return unless current?(attempt)

      connection = @ad.project.ads_connection
      return fail_with("Ads were disconnected or switched to another account. Reconnect that account, then resume.") unless @ad.manageable_with?(connection)

      reason = AdsConnection::CONNECTOR_GONE if connection.connector_gone?
      reason ||= Access.workspace_block_reason(@ad.project) unless @ad.demo?
      return fail_with(reason) if reason

      build(Ads.client_for(connection), attempt)
    rescue Superseded
      nil
    rescue NumberUnavailable => error
      fail_with(error.message)
    rescue Meta::Client::Error => error
      connection&.note_error!(error)
      fail_with(error.display_message)
    rescue StandardError => error
      # Never let Sidekiq retry a create on its own.
      Rails.logger.error("Ad #{@ad.id} setup failed: #{error.class}: #{error.message}")
      fail_with("Something went wrong while setting up the ad. Resume to try again.")
    end

    # Deletes a never-published ad, including whatever Meta already holds.
    def discard
      raise Failure, "Published ads are kept with their results. Pause it instead." unless @ad.discardable?

      connection = @ad.project.ads_connection
      if !@ad.demo? && @ad.manageable_with?(connection)
        client = Ads.client_for(connection)
        campaign_id = @ad.meta_campaign_id.presence
        campaign_id ||= client.find_campaign(@ad.ad_account_id, @ad.meta_name) if @ad.create_step.present?
        client.delete_object(campaign_id) if campaign_id
      end
      @ad.destroy!
    rescue Meta::Client::Error => error
      connection.note_error!(error)
      raise Failure, "Meta would not delete the paused campaign: #{error.display_message}"
    end

    private

    def current?(attempt)
      @ad.reload.state == "creating" && @ad.create_attempt == attempt
    end

    def build(client, attempt)
      @resuming = attempt > 1 || @ad.create_step.present?
      @ad.update!(whatsapp_number: whatsapp_number) if @ad.whatsapp_number.blank?
      account = @ad.ad_account_id

      step(attempt, "campaign", :meta_campaign_id, find: -> { client.find_campaign(account, @ad.meta_name) }) do
        client.create_campaign(account, Payloads.campaign(@ad))
      end
      step(attempt, "ad_set", :meta_adset_id, find: -> { client.find_adset(@ad.meta_campaign_id, @ad.meta_name) }) do
        client.create_adset(account, Payloads.ad_set(@ad, campaign_id: @ad.meta_campaign_id))
      end
      # A duplicate creative can never deliver or spend, so it is not looked up.
      step(attempt, "creative", :meta_creative_id) do
        client.create_creative(account, Payloads.creative(@ad))
      end
      step(attempt, "ad", :meta_ad_id, find: -> { client.find_ad(@ad.meta_adset_id, @ad.meta_name) }) do
        client.create_ad(account, Payloads.ad(@ad, ad_set_id: @ad.meta_adset_id, creative_id: @ad.meta_creative_id))
      end

      @ad.update!(state: "ready", effective_status: "PAUSED", create_step: nil, last_error: nil)
    end

    def step(attempt, name, column, find: nil)
      raise Superseded unless current?(attempt)
      return if @ad[column].present?

      @ad.update!(create_step: name, claimed_at: Time.current)
      id = (find.call if @resuming && find) || yield
      @ad.update!(column => id, create_step: nil)
    end

    # Read from Meta by phone number id at creation, because the saved display
    # number can be stale, and an ad pointing at another number loses every lead.
    def whatsapp_number
      account = @ad.project.whatsapp_account
      number = if @ad.demo?
        account&.display_phone.presence || "0000000000"
      else
        Meta::Client.new(account).get(account.phone_number_id, params: { fields: "display_phone_number" })["display_phone_number"]
      end
      digits = number.to_s.gsub(/\D/, "")
      raise NumberUnavailable, "Meta did not return the WhatsApp number for this workspace" if digits.blank?

      digits
    rescue Meta::Client::Error => error
      raise NumberUnavailable, "Could not read the WhatsApp number. Reconnect WhatsApp, then resume. #{error.display_message}"
    end

    def fail_with(message)
      @ad.update!(state: "create_failed", last_error: message)
    end
  end
end
