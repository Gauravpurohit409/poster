require "rails_helper"

RSpec.describe "Campaign wizard", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { create(:user) }
  let!(:utility) { create(:template, user: user, status: "approved", name: "order_ready", category: "UTILITY") }
  let!(:marketing) { create(:template, user: user, status: "approved", name: "festive_offer", category: "MARKETING", footer_text: "Reply STOP to opt out") }
  let!(:draft_template) { create(:template, user: user, status: "draft", name: "hidden_draft") }

  before { sign_in user }

  it "shows search, category tabs, approved templates, and a preview" do
    get new_campaign_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Search templates")
    expect(response.body).to include("Marketing")
    expect(response.body).to include("Utility")
    expect(response.body).to include("Authentication")
    expect(response.body).to include("order_ready")
    expect(response.body).to include("festive_offer")
    expect(response.body).not_to include("hidden_draft")
    expect(response.body).to include("data-testid=\"template-preview\"")
    expect(response.body).to include("Contacts")
    expect(response.body).to include("Paste numbers")
    expect(response.body).to include("CSV upload")
    expect(response.body).to include("Audience summary")
    expect(response.body).to include("No tags or lists yet")
  end

  it "shows tag and list chips when the workspace has them" do
    user.tags.create!(name: "vip")
    user.contact_lists.create!(name: "Weekend")

    get new_campaign_path

    expect(response.body).to include("Tag · vip")
    expect(response.body).to include("List · Weekend")
    expect(response.body).not_to include("No tags or lists yet")
  end

  it "saves an incomplete draft from the first step" do
    expect {
      post campaigns_path, params: {
        intent: "draft",
        campaign: { name: "Early draft", template_id: utility.id }
      }
    }.to change(Campaign, :count).by(1)

    campaign = Campaign.last
    expect(campaign).to be_draft
    expect(campaign.recipients).to be_empty
    expect(response).to redirect_to(campaign)
  end

  it "creates a contacts campaign without extra consent when everyone is opted in" do
    Consent.record!(user: user, phone_number: "919830001111", source: "manual_entry", wording: "Portal")

    post campaigns_path, params: {
      intent: "draft",
      audience_source: "contacts",
      contact_selection: "all_opted_in",
      campaign: { name: "Directory send", template_id: utility.id },
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    }

    campaign = Campaign.last
    expect(response).to redirect_to(campaign)
    expect(campaign.audience_source).to eq("contacts")
    expect(campaign.recipients.map(&:phone_number)).to eq([ "919830001111" ])
  end

  it "launches immediately from the wizard" do
    post campaigns_path, params: {
      intent: "launch",
      send_mode: "now",
      audience_text: "919830001111",
      consent_confirmed: "1",
      consent_source_note: "Checkout form",
      campaign: { name: "Send now", template_id: utility.id },
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    }

    campaign = Campaign.last
    expect(response).to redirect_to(campaign)
    expect(campaign.reload.status).to eq("running")
  end

  it "schedules from the wizard in the workspace timezone" do
    date = 1.day.from_now.in_time_zone.strftime("%Y-%m-%d")
    post campaigns_path, params: {
      intent: "launch",
      send_mode: "schedule",
      schedule_date: date,
      schedule_time: "10:30",
      audience_text: "919830001111",
      consent_confirmed: "1",
      consent_source_note: "Checkout form",
      campaign: { name: "Later", template_id: utility.id },
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    }

    campaign = Campaign.last
    expect(campaign.reload.status).to eq("scheduled")
    expect(campaign.scheduled_at).to eq(Time.zone.parse("#{date} 10:30"))
  end

  it "resumes a draft in the wizard" do
    campaign = user.campaigns.create!(template: utility, name: "Resume me", default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" })
    campaign.recipients.create!(phone_number: "919830001111")

    get edit_campaign_path(campaign)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Resume me")
    expect(response.body).to include("919830001111")
    expect(response.body).to include(utility.name)
    expect(response.body).to include("value=\"#{utility.id}\"")
  end

  it "keeps the saved template, consent, and schedule when a draft is resumed" do
    post campaigns_path, params: {
      intent: "draft",
      send_mode: "schedule",
      schedule_date: "2027-01-05",
      schedule_time: "10:30",
      audience_text: "919830001111",
      consent_confirmed: "1",
      consent_source_note: "Checkout form",
      campaign: { name: "Resume state", template_id: utility.id },
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    }
    campaign = Campaign.last

    get edit_campaign_path(campaign)

    expect(response.body).to include("value=\"#{utility.id}\"")
    expect(response.body).to include("Checkout form")
    expect(response.body).to include("checked")
    expect(response.body).to include("2027-01-05")
    expect(response.body).to include("10:30")
  end

  it "returns an audience preview summary" do
    Consent.revoke!(user: user, phone_number: "919830009999", reason: "stop")

    post audience_preview_campaigns_path, params: {
      audience_source: "paste",
      audience_text: "919830001111\n919830001111\nbad\n919830009999",
      campaign: { template_id: utility.id }
    }, as: :json

    body = response.parsed_body
    expect(body["total"]).to eq(1)
    expect(body["duplicates_removed"]).to eq(1)
    expect(body["invalid_numbers"]).to eq([ "bad" ])
    expect(body["opted_out_excluded"]).to eq(1)
    expect(body["estimated_cost"].to_d).to eq(Campaign::DELIVERY_RATES["UTILITY"])
  end
end
