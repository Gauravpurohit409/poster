class ScheduledCampaignSweepJob < ApplicationJob
  queue_as :campaigns

  SWEEP_EVERY = 30.seconds

  def perform
    Campaign.where(status: "scheduled").where(scheduled_at: ..Time.current).find_each do |campaign|
      CampaignSenderJob.perform_later(campaign.id)
    end
  ensure
    self.class.set(wait: SWEEP_EVERY).perform_later unless Rails.env.test?
  end
end
