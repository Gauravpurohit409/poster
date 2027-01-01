class AdSyncSweepJob < ApplicationJob
  SWEEP_EVERY = 2.minutes
  # Ads in review change soonest; the rest are read less often to stay under
  # Meta's rate limits.
  REVIEW_INTERVAL = 2.minutes
  INTERVAL = 15.minutes
  # Results keep settling for a few days after an ad ends.
  SETTLING = 3.days

  def perform
    expire_connections
    fail_interrupted_creates
    due_ads.group_by(&:project_id).each_value { |ads| sync(ads) }
  ensure
    self.class.set(wait: SWEEP_EVERY).perform_later unless Rails.env.test?
  end

  private

  def expire_connections
    AdsConnection.where(status: "connected").where(token_expires_at: ..Time.current).find_each(&:reconnect_required!)
  end

  def fail_interrupted_creates
    Ad.where(state: "creating").where(claimed_at: ..Ad::STALE_CREATE.ago)
      .update_all(state: "create_failed", last_error: "Setup was interrupted. Resume to finish it.", updated_at: Time.current)
  end

  def due_ads
    ads = Ad.where(state: %w[ready publishing published paused]).where("end_at > ?", SETTLING.ago)
    in_review = ads.where(effective_status: %w[PENDING_REVIEW IN_PROCESS]).where("synced_at IS NULL OR synced_at <= ?", REVIEW_INTERVAL.ago)
    in_review.or(ads.where("synced_at IS NULL OR synced_at <= ?", INTERVAL.ago)).includes(:project).to_a
  end

  def sync(ads)
    # Marked first, so a second sweep chain does not read the same ads again.
    Ad.where(id: ads.map(&:id)).update_all(synced_at: Time.current)
    Ads::StatusSync.new(ads.first.project).call(ads)
  rescue StandardError => error
    # One project's problem must not stop the others being read.
    Rails.logger.warn("Ad sync skipped for project #{ads.first.project_id}: #{error.class}: #{error.message}")
  end
end
