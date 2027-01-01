class CreateAdJob < ApplicationJob
  def perform(ad_id, attempt)
    Ads::Creator.new(Ad.find(ad_id)).run(attempt)
  end
end
