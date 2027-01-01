module Ads
  # Reads review status and results for one project's ads, in two requests.
  class StatusSync
    class Failure < StandardError; end

    THROTTLE_BACKOFF = 5.minutes

    def initialize(project)
      @connection = project.ads_connection
    end

    def call(ads)
      ads = ads.select { |ad| ad.meta_ad_id.present? && ad.manageable_with?(@connection) }
      return if ads.empty?
      if !@connection.demo? && @connection.throttled?
        raise Failure, "Meta is rate limiting this ad account. Results update again shortly."
      end

      client = Ads.client_for(@connection)
      statuses = client.ad_statuses(ads.map(&:meta_ad_id))
      results = client.campaign_insights(@connection.ad_account_id, ads.map(&:meta_campaign_id))
      ads.each { |ad| apply(ad, statuses[ad.meta_ad_id], results[ad.meta_campaign_id]) }
    rescue Meta::Client::RateLimitError => error
      @connection.update!(throttled_until: THROTTLE_BACKOFF.from_now)
      raise Failure, "Meta is rate limiting this ad account. #{error.display_message}"
    rescue Meta::Client::Error => error
      @connection.note_error!(error)
      raise Failure, "Could not refresh from Meta: #{error.display_message}"
    end

    private

    def apply(ad, status, results)
      attributes = { synced_at: Time.current }
      if status
        attributes[:effective_status] = status[:effective_status]
        attributes[:review_feedback] = status[:feedback]
      end
      # Meta leaves out campaigns with no delivery, so absent results stay as they were.
      attributes.merge!(results, results_synced_at: Time.current) if results
      ad.update!(attributes)
    end
  end
end
