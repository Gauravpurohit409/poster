require "rails_helper"

RSpec.describe ScheduledCampaignSweepJob do
  it "enqueues due scheduled campaigns" do
    user = create(:user)
    template = create(:template, user: user, status: "approved")
    due = user.campaigns.create!(template: template, name: "Due", status: "scheduled", scheduled_at: 30.seconds.ago, default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" })
    later = user.campaigns.create!(template: template, name: "Later", status: "scheduled", scheduled_at: 2.hours.from_now, default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" })

    expect {
      described_class.perform_now
    }.to have_enqueued_job(CampaignSenderJob).with(due.id)

    expect(CampaignSenderJob).not_to have_been_enqueued.with(later.id)
  end
end
