module Ads
  # Turns an ad on and off. Publishing activates the ad and ad set first and the
  # campaign last, so nothing delivers until every level succeeded.
  class Publisher
    class Failure < StandardError; end

    def initialize(ad)
      @ad = ad
      @connection = ad.project.ads_connection
    end

    def publish
      check_publishable!
      previous = claim
      begin
        activate(previous)
      rescue Meta::Client::Error => error
        @connection.note_error!(error)
        settle_failed_publish(previous, error)
      end
      SimulateAdReviewJob.set(wait: SimulateAdReviewJob::REVIEW_DELAY).perform_later(@ad.id) if @ad.demo?
      true
    end

    # Returns false, with the reason on the ad, when Meta could not be told to stop.
    def pause
      client = pausing_client
      if client.nil?
        @ad.update!(pause_error: "Poster no longer has access to this ad account.")
        return false
      end

      @ad.with_lock do
        client.set_status(@ad.meta_campaign_id, "PAUSED")
        @ad.update!(state: "paused", paused_at: Time.current, effective_status: "CAMPAIGN_PAUSED", pause_error: nil)
      end
      true
    rescue Meta::Client::Error => error
      @connection.note_error!(error)
      @ad.update!(pause_error: error.display_message)
      false
    end

    private

    def pausing_client
      return DemoClient.new if @ad.demo?

      Ads.client_for(@connection) if @ad.manageable_with?(@connection) && @ad.meta_campaign_id.present?
    end

    def check_publishable!
      reason = Access.run_block_reason(@ad.project, @connection)
      raise Failure, reason if reason
      raise Failure, "This ad belongs to a different ad account from the one connected now." unless @ad.manageable_with?(@connection)
      raise Failure, "The end date has passed. Create a new ad." if @ad.ended?
      unless same_number?(@ad.project)
        raise Failure, "This ad opens a chat with a number this workspace no longer uses. Create a new ad."
      end
      raise Failure, "Check the preview before publishing." if @ad.previewed_at.nil?

      Connector.new(project: @ad.project).refresh
      issue = @connection.reload.readiness_issues.first
      raise Failure, issue if issue
    rescue Connector::Failure => error
      raise Failure, error.message
    end

    def same_number?(project)
      @ad.demo? || @ad.phone_number_id == project.whatsapp_account&.phone_number_id
    end

    # What may have been taken away since the checks that came before the claim.
    def withdrawn_reason(connection)
      project = Project.find(@ad.project_id)
      Access.run_block_reason(project, connection) ||
        ("The ad account or WhatsApp number changed." unless @ad.manageable_with?(connection) && same_number?(project))
    end

    def claim
      @ad.with_lock do
        raise Failure, "This ad is already being published or cannot be published." unless @ad.publishable?

        previous = @ad.state
        @ad.update!(state: "publishing", last_error: nil, pause_error: nil)
        previous
      end
    end

    def activate(previous)
      client = Ads.client_for(@connection)
      client.set_status(@ad.meta_ad_id, "ACTIVE")
      client.set_status(@ad.meta_adset_id, "ACTIVE")
      refused = AdsConnection.locked_for(@ad.project) do |connection|
        @ad.lock!
        raise Failure, "The ad was paused while it was being published." unless @ad.state == "publishing"

        reason = withdrawn_reason(connection)
        if reason
          @ad.update!(state: previous, last_error: "The ad was not published. #{reason}")
        else
          client.set_status(@ad.meta_campaign_id, "ACTIVE")
          @ad.update!(state: "published", published_at: Time.current, paused_at: nil, effective_status: "PENDING_REVIEW")
        end
        reason
      end
      raise Failure, @ad.last_error if refused
    end

    # A failed call can still have reached Meta, so stop the campaign before
    # saying nothing is running.
    def settle_failed_publish(previous, error)
      Ads.client_for(@connection).set_status(@ad.meta_campaign_id, "PAUSED")
      @ad.update!(state: previous, last_error: "Meta did not publish the ad, and it is not spending. #{error.display_message}")
      raise Failure, @ad.last_error
    rescue Meta::Client::Error
      @ad.update!(
        state: "published",
        published_at: @ad.published_at || Time.current,
        effective_status: nil,
        last_error: "Poster could not confirm whether Meta published this ad, so it may be spending. Pause it here or in Ads Manager. #{error.display_message}"
      )
      raise Failure, @ad.last_error
    end
  end
end
