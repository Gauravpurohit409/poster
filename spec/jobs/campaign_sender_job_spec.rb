require "rails_helper"

RSpec.describe CampaignSenderJob do
  it "does not queue a recipient who opted out before the send started" do
    user = create(:user)
    template = create(:template, user: user, status: "approved", category: "UTILITY")
    campaign = user.campaigns.create!(
      template: template,
      name: "Pickup",
      status: "running",
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    )
    stopped = campaign.recipients.create!(phone_number: "919830001111")
    keep = campaign.recipients.create!(phone_number: "919830002222")
    Consent.revoke!(user: user, phone_number: stopped.phone_number, reason: "stop")

    expect {
      described_class.perform_now(campaign.id)
    }.to have_enqueued_job(SendMessageJob).with(keep.id)

    expect(stopped.reload.status).to eq("failed")
    expect(stopped.error_code).to eq("opted_out")
    expect(keep.reload.status).to eq("queued")
  end
end
