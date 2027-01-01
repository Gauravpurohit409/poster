redis_url = ENV.fetch("REDIS_URL", "redis://localhost:6379/0")

Sidekiq.configure_server do |config|
  config.redis = { url: redis_url }
  config.on(:startup) do
    unless Rails.env.test?
      ScheduledCampaignSweepJob.perform_later
      AdSyncSweepJob.perform_later
    end
  end
end

Sidekiq.configure_client do |config|
  config.redis = { url: redis_url }
end
