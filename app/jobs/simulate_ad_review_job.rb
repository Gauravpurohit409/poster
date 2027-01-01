class SimulateAdReviewJob < ApplicationJob
  REVIEW_DELAY = 4.seconds

  def perform(ad_id)
    ad = Ad.find(ad_id)
    return unless ad.demo? && ad.state == "published"

    Ads::StatusSync.new(ad.project).call([ ad ])
  end
end
