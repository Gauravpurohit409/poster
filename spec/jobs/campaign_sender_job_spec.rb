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

  it "does not deliver a scheduled send to opted-out or blocked contacts" do
    campaign = scheduled_campaign(scheduled_at: 1.minute.ago)
    user = campaign.user
    opted_out = campaign.recipients.create!(phone_number: "919830002222")
    blocked = campaign.recipients.create!(phone_number: "919830003333")
    Consent.revoke!(user: user, phone_number: opted_out.phone_number, reason: "stop")
    user.contacts.create!(phone_number: blocked.phone_number, blocked_at: Time.current)

    described_class.perform_now(campaign.id)
    campaign.recipients.find_each { |recipient| SendMessageJob.perform_now(recipient.id) }

    expect(campaign.recipients.find_by!(phone_number: "919830001111").reload.status).to eq("sent")
    expect(opted_out.reload.status).to eq("failed")
    expect(opted_out.error_code).to eq("opted_out")
    expect(blocked.reload.status).to eq("failed")
    expect(blocked.error_code).to eq("blocked")
  end
end
