require "rails_helper"

RSpec.describe "Contacts without a phone number", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { create(:user) }
  let(:project) { user.primary_project }
  let!(:lead) { project.contacts.create!(bsuid: "IN.100", username: "asha.m", source: "whatsapp_ad") }

  before { sign_in user }

  it "lists, finds, shows, and saves them" do
    get contacts_path(q: "@asha")
    expect(response.body).to include("@asha.m", "WhatsApp ad")

    get edit_contact_path(lead)
    expect(response.body).to include("WhatsApp user ID", "IN.100")

    patch contact_path(lead), params: { contact: { first_name: "Asha", phone_number: "", source: "whatsapp_ad" } }
    expect(response).to redirect_to(edit_contact_path(lead))
    expect(lead.reload).to have_attributes(first_name: "Asha", phone_number: nil)
  end

  it "exports the username" do
    get export_contacts_path

    expect(CSV.parse(response.body, headers: true).first.to_h).to include("username" => "asha.m", "phone" => nil, "source" => "WhatsApp ad")
  end

  it "leaves them out of campaigns and says why" do
    listed = project.contacts.create!(phone_number: "919830001111", source: "website_form")
    Consent.record!(project: project, phone_number: listed.phone_number, source: "website_form", wording: "Joined")

    post broadcast_contacts_path, params: { contact_ids: [ lead.id, listed.id ] }

    expect(session[:broadcast_audience]).to eq([ "919830001111" ])
    expect(flash[:notice]).to include("1 contact has no phone number")
    expect(Campaigns::AudienceDirectory.new(project: project).entries.map(&:phone)).to eq([ "919830001111" ])

    get new_campaign_path
    expect(response).to have_http_status(:ok)
  end

  it "can be opted out by hand" do
    post bulk_contacts_path, params: { bulk_action: "opt_out", contact_ids: [ lead.id ] }

    expect(lead.reload).to be_opted_out
  end

  it "does not upset the opted-in filter for everyone else" do
    listed = project.contacts.create!(phone_number: "919830001111", source: "website_form")
    Consent.record!(project: project, phone_number: listed.phone_number, source: "website_form", wording: "Joined")
    Consent.revoke!(project: project, bsuid: lead.bsuid, reason: "stop")
    filter = ->(value) { Contacts::Query.call(project: project, params: { filters: [ { field: "opted_in", value: value } ] }).records.to_a }

    expect(filter.call("true")).to eq([ listed ])
    expect(filter.call("false")).to eq([ lead ])
  end

  it "counts them once on the dashboard" do
    Consent.revoke!(project: project, bsuid: lead.bsuid, reason: "stop")

    get dashboard_path

    expect(response.body).to include("1 contact<")
  end
end
