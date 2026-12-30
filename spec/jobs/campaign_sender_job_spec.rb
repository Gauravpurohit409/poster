require "rails_helper"

RSpec.describe CampaignSenderJob do
  def scheduled_campaign(scheduled_at:)
    user = create(:user)
    template = create(:template, user: user, status: "approved")
    campaign = user.campaigns.create!(
      template: template,
      name: "Later",
      status: "scheduled",
      scheduled_at: scheduled_at,
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    )
    campaign.recipients.create!(phone_number: "919830001111")
    campaign
  end

  it "starts a due scheduled campaign" do
    campaign = scheduled_campaign(scheduled_at: 1.minute.ago)

    described_class.perform_now(campaign.id)

    expect(campaign.reload.status).to eq("running")
    expect(campaign.recipients.first.reload.status).to eq("queued")
  end

  it "does not send a future scheduled campaign and queues it again" do
    campaign = scheduled_campaign(scheduled_at: 1.hour.from_now)

    expect {
      described_class.perform_now(campaign.id)
    }.to have_enqueued_job(described_class)

    expect(campaign.reload.status).to eq("scheduled")
    expect(campaign.recipients.first.reload.status).to eq("pending")
  end

  it "does not enqueue a second send after the first worker claimed the recipients" do
    campaign = scheduled_campaign(scheduled_at: 1.minute.ago)

    described_class.perform_now(campaign.id)
    expect {
      described_class.perform_now(campaign.id)
    }.not_to have_enqueued_job(SendMessageJob)

    expect(campaign.recipients.first.reload.status).to eq("queued")
  end
end
