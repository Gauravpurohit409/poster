require "rails_helper"

RSpec.describe "Campaign list", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { create(:user) }
  let(:template) { create(:template, user: user, status: "approved", name: "order_ready") }

  before { sign_in user }

  def create_campaign(name, **attrs)
    user.campaigns.create!({ name: name, template: template, status: "draft", total_recipients: 4 }.merge(attrs))
  end

  it "shows the empty state when the workspace has no campaigns" do
    get campaigns_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("No campaigns yet")
    expect(response.body).to include("Last 30 days")
    expect(response.body).to include("A 7, 30, or 90 day selector is still an open decision.")
    expect(response.body).to include("Opted-in audience only")
    expect(response.body).to include("STOP replies excluded")
    expect(response.body).to include("Meta-approved template")
    expect(response.body).to include("Replies go to Live Chat")
  end

  it "lists campaign columns, Sending for a live campaign, and a link to the detail page" do
    campaign = create_campaign(
      "Saturday pickup reminders",
      status: "running",
      sent_count: 4,
      delivered_count: 3,
      read_count: 1,
      started_at: 1.hour.ago
    )
    campaign.recipients.create!(phone_number: "919830001111", status: "read")
    InboundMessage.create!(whatsapp_account: user.whatsapp_account, wa_message_id: "list-1", from_number: "919830001111", body: "On my way", received_at: Time.current)

    get campaigns_path

    expect(response.body).to include("Saturday pickup reminders")
    expect(response.body).to include("order_ready")
    expect(response.body).to include("Created at")
    expect(response.body).to include("Sending")
    expect(response.body).to include("Audience")
    expect(response.body).to include("Sent")
    expect(response.body).to include("Read")
    expect(response.body).to include("Replies")
    expect(response.body).to include("4 (100%)")
    expect(response.body).to include("3 (75%)")
    expect(response.body).to include("1 (33%)")
    expect(response.body).to include(campaign_path(campaign))
    expect(response.body).to include("Active 1")
    expect(response.body).to include("1–1 of 1")
  end

  it "searches, filters by status, and keeps chip counts on the current search" do
    create_campaign("Saturday pickup reminders", status: "completed")
    create_campaign("Evening restock ping", status: "draft")

    get campaigns_path, params: { q: "pickup" }

    expect(response.body).to include("Saturday pickup reminders")
    expect(response.body).not_to include("Evening restock ping")
    expect(response.body).to include("All 1")
    expect(response.body).to include("Completed 1")
    expect(response.body).to include("Draft 0")

    get campaigns_path, params: { status: "draft" }

    expect(response.body).to include("Evening restock ping")
    expect(response.body).not_to include("Saturday pickup reminders")
  end

  it "shows a no-results state with Clear filters" do
    create_campaign("Saturday pickup reminders")

    get campaigns_path, params: { q: "missing-name" }

    expect(response.body).to include("No campaigns match these filters")
    expect(response.body).to include("Clear filters")
    expect(response.body).not_to include("No campaigns yet")
  end

  it "filters the list by the created-date preset and posts the preset value" do
    create_campaign("Today send", created_at: Time.zone.now)
    create_campaign("Old send", created_at: 20.days.ago)

    get campaigns_path

    expect(response.body).to include('<option value="7d">Last 7 days</option>')
    expect(response.body).to include('<option selected="selected" value="">Any date</option>')

    get campaigns_path, params: { range: "7d" }

    expect(response.body).to include("Today send")
    expect(response.body).not_to include("Old send")
    expect(response.body).to include('<option selected="selected" value="7d">Last 7 days</option>')
  end

  it "sorts and paginates from query params" do
    create_campaign("Alpha campaign", created_at: 2.days.ago)
    create_campaign("Zulu campaign", created_at: 1.day.ago)
    10.times { |index| create_campaign("Filler #{index}", created_at: index.hours.ago) }

    get campaigns_path, params: { sort: "name", dir: "asc", per: 10, page: 1 }

    expect(response.body).to include("Alpha campaign")
    expect(response.body).to include("1–10 of 12")
    expect(response.body).to include("Next")

    get campaigns_path, params: { sort: "name", dir: "asc", per: 10, page: 2 }

    expect(response.body).to include("Zulu campaign")
    expect(response.body).to include("11–12 of 12")
  end

  it "does not show another workspace's campaigns" do
    other = create(:user)
    other_template = create(:template, user: other, status: "approved")
    other.campaigns.create!(name: "Secret campaign", template: other_template)
    create_campaign("Visible campaign")

    get campaigns_path

    expect(response.body).to include("Visible campaign")
    expect(response.body).not_to include("Secret campaign")
  end
end
