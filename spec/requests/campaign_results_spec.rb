require "rails_helper"

RSpec.describe "Campaign results", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { create(:user) }
  let(:template) do
    create(
      :template,
      user: user,
      status: "approved",
      header_text: "Northwind Grocery",
      body: "Hi {{1}}, order {{2}} is packed and waiting at the counter.",
      example_values: { "body_1" => "Asha", "body_2" => "NW-1042" }
    )
  end
  let(:campaign) do
    user.campaigns.create!(
      name: "Saturday pickup reminders",
      template: template,
      status: "completed",
      total_recipients: 4,
      sent_count: 3,
      delivered_count: 3,
      read_count: 1,
      failed_count: 1,
      started_at: 1.day.ago,
      completed_at: 1.day.ago + 10.minutes,
      default_parameters: { "body_1" => "neighbour", "body_2" => "NW-2000" }
    )
  end

  before do
    campaign.recipients.create!(
      phone_number: "919830001111",
      parameters: { "body_1" => "Meera", "body_2" => "NW-2041" },
      status: "delivered",
      sent_at: 1.day.ago,
      delivered_at: 1.day.ago + 2.minutes
    )
    campaign.recipients.create!(
      phone_number: "919830002222",
      parameters: { "body_1" => "Rahul", "body_2" => "NW-2042" },
      status: "read",
      sent_at: 1.day.ago,
      delivered_at: 1.day.ago + 2.minutes,
      read_at: 1.day.ago + 8.minutes
    )
    campaign.recipients.create!(
      phone_number: "919830003333",
      parameters: { "body_1" => "Isha", "body_2" => "NW-2043" },
      status: "delivered",
      sent_at: 1.day.ago,
      delivered_at: 1.day.ago + 3.minutes
    )
    campaign.recipients.create!(
      phone_number: "919830000000",
      parameters: { "body_1" => "Dev", "body_2" => "NW-2044" },
      status: "failed",
      error_code: "131026",
      error_message: "Message undeliverable. Demo mode fails numbers that end in 0000."
    )
    sign_in user
  end

  it "shows the detail header, funnel, details card, preview, and recipient table" do
    get campaign_path(campaign)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Saturday pickup reminders")
    expect(response.body).to include("Back to campaigns")
    expect(response.body).to include("Refresh")
    expect(response.body).to include("Overview")
    expect(response.body).to include("Delivered")
    expect(response.body).to include("Details")
    expect(response.body).to include("Estimated cost")
    expect(response.body).to include("Template as sent")
    expect(response.body).to include("Hi Meera, order NW-2041 is packed")
    expect(response.body).to include("Search by phone or name")
    expect(response.body).to include("Failure reason")
    expect(response.body).to include("Export CSV")
    expect(response.body).to include("Message undeliverable")
    expect(response.body).to include("Failure summary")
    expect(response.body).to include("131026")
  end

  it "filters recipients when a funnel tab is selected" do
    get campaign_path(campaign, funnel: "failed")

    expect(response.body).to include("919830000000")
    expect(response.body).not_to include("919830001111")
    expect(response.body).to include("1–1 of 1")
  end

  it "searches recipients by phone or name and filters by status" do
    get campaign_path(campaign, q: "Meera")
    expect(response.body).to include("919830001111")
    expect(response.body).not_to include("919830002222")

    get campaign_path(campaign, q: "919830002222")
    expect(response.body).to include("Rahul")
    expect(response.body).to include("919830002222")
    expect(response.body).not_to include("919830001111")

    get campaign_path(campaign, status: "read")
    expect(response.body).to include("919830002222")
    expect(response.body).not_to include("919830001111")
  end

  it "paginates the recipient table" do
    12.times do |index|
      campaign.recipients.create!(
        phone_number: "91981111#{format("%04d", index)}",
        parameters: { "body_1" => "Guest #{index}", "body_2" => "NW-#{index}" },
        status: "pending"
      )
    end
    campaign.update!(total_recipients: 16)

    get campaign_path(campaign, per: 10)
    expect(response.body).to include("1–10 of 16")
    expect(response.body).to include("Next")

    get campaign_path(campaign, per: 10, page: 2)
    expect(response.body).to include("11–16 of 16")
    expect(response.body).to include("Previous")
  end

  it "exports the filtered recipient list as CSV" do
    get export_campaign_path(campaign, funnel: "failed")

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/csv")
    expect(response.body).to include("phone,name,status,error_code,failure_reason")
    expect(response.body).to include("919830000000")
    expect(response.body).to include("131026")
    expect(response.body).not_to include("919830001111")
  end

  it "counts a reply that arrived after the campaign started" do
    user.whatsapp_account.inbound_messages.create!(
      wa_message_id: "wamid.reply.1",
      from_number: "919830001111",
      body: "Thanks",
      received_at: 1.day.ago + 20.minutes
    )

    get campaign_path(campaign, funnel: "replied")

    expect(response.body).to include("Replied")
    expect(response.body).to include("919830001111")
    expect(response.body).not_to include("919830002222")
  end

  it "does not export another workspace's campaign" do
    other = create(:user)
    sign_in other

    get export_campaign_path(campaign)

    expect(response).to have_http_status(:not_found)
  end
end
