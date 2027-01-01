require "rails_helper"

RSpec.describe "Plan verification", type: :request do
  include Devise::Test::IntegrationHelpers
  include ActiveJob::TestHelper

  def add_member(project, role)
    user = create(:user)
    user.memberships.create!(project: project, role: role)
    user
  end

  def inbound_payload(phone_number_id:, message_id:, from:, body:)
    {
      "value" => {
        "metadata" => { "phone_number_id" => phone_number_id },
        "messages" => [ { "id" => message_id, "from" => from, "timestamp" => Time.current.to_i.to_s, "type" => "text", "text" => { "body" => body } } ]
      }
    }
  end

  it "lets the same user launch on a project they own and only chat or edit attributes where they are an agent" do
    owner = create(:user)
    host = create(:user)
    project_a = owner.primary_project
    project_b = host.primary_project
    owner.memberships.create!(project: project_b, role: "agent")
    template = create(:template, user: owner, project: project_a, status: "approved")
    project_b.contact_attribute_definitions.create!(key: "city", label: "City", position: 0)
    contact_b = project_b.contacts.create!(phone_number: "919830001111", name: "Asha")
    project_b.whatsapp_account.inbound_messages.create!(wa_message_id: "in-b", from_number: contact_b.phone_number, body: "Hello", received_at: Time.current)

    sign_in owner
    post switch_project_path(project_a)
    post campaigns_path, params: {
      intent: "launch",
      send_mode: "now",
      audience_text: "919830009999",
      consent_confirmed: "1",
      consent_source_note: "Checkout form",
      campaign: { name: "Owner send", template_id: template.id },
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    }
    expect(project_a.campaigns.find_by(name: "Owner send").status).to eq("running")

    post switch_project_path(project_b)
    get campaigns_path
    expect(response).to redirect_to(inbox_path)

    patch contact_path(contact_b), params: { contact: { attribute_values: { city: "Kolkata" } } }
    expect(contact_b.reload.attribute_value("city")).to eq("Kolkata")

    post inbox_reply_path, params: { number: contact_b.phone_number, body: "On it" }
    expect(project_b.outbound_messages.last.body).to eq("On it")
  end

  it "switches the dashboard to the selected project and creates an empty demo project" do
    user = create(:user)
    first = user.primary_project
    first.contacts.create!(phone_number: "919830001111", name: "First desk")
    sign_in user

    post projects_path, params: { name: "Second desk" }
    second = user.projects.find_by!(name: "Second desk")
    expect(response).to redirect_to(dashboard_path)
    expect(second.whatsapp_account).to be_demo_mode
    expect(second.contacts).to be_empty
    expect(second.memberships.find_by(user: user).role).to eq("owner")

    get contacts_path
    expect(response.body).not_to include("First desk")

    post switch_project_path(first)
    get contacts_path
    expect(response.body).to include("First desk")
  end

  it "revokes, excludes, and confirms STOP and a new opt-out keyword only when the toggle is on" do
    user = create(:user)
    project = user.primary_project
    account = project.whatsapp_account
    account.update!(phone_number_id: "222", demo_mode: true)
    setting = OptSetting.ensure_for!(project)
    setting.update!(opt_out_keywords: setting.opt_out_keywords + [ "leave me" ], opt_out_reply_enabled: false)
    template = create(:template, user: user, project: project, status: "approved")
    Consent.record!(project: project, phone_number: "919830001111", source: "manual_entry", wording: "Desk")
    Consent.record!(project: project, phone_number: "919830002222", source: "manual_entry", wording: "Desk")

    Inbox::ApplyInboundMessages.call(inbound_payload(phone_number_id: "222", message_id: "wamid.stop", from: "919830001111", body: "STOP"))
    expect(Consent.find_by(project: project, phone_number: "919830001111").revoked_at).to be_present
    expect(project.outbound_messages.where(kind: "opt_out_confirmation")).to be_empty
    expect(Contacts::Sendable.excluded?(project: project, phone_number: "919830001111")).to be(true)

    Inbox::ApplyInboundMessages.call(inbound_payload(phone_number_id: "222", message_id: "wamid.leave", from: "919830002222", body: "leave me"))
    expect(Consent.find_by(project: project, phone_number: "919830002222").revoked_at).to be_present
    expect(project.outbound_messages.where(kind: "opt_out_confirmation")).to be_empty

    setting.update!(opt_out_reply_enabled: true)
    Consent.record!(project: project, phone_number: "919830003333", source: "manual_entry", wording: "Desk")
    Inbox::ApplyInboundMessages.call(inbound_payload(phone_number_id: "222", message_id: "wamid.stop-on", from: "919830003333", body: "STOP"))
    expect(project.outbound_messages.where(kind: "opt_out_confirmation", to_number: "919830003333").count).to eq(1)

    campaign = project.campaigns.create!(name: "After stop", template: template, status: "running", started_at: Time.current)
    recipient = campaign.recipients.create!(phone_number: "919830001111", status: "queued")
    SendMessageJob.perform_now(recipient.id)
    expect(recipient.reload.status).to eq("failed")
    expect(recipient.error_code).to eq("opted_out")

    account.inbound_messages.create!(wa_message_id: "in-window", from_number: "919830001111", body: "Hello", received_at: Time.current)
    sign_in user
    post inbox_reply_path, params: { number: "919830001111", body: "We can still reply here" }
    expect(project.outbound_messages.where(kind: "chat", to_number: "919830001111").last.body).to eq("We can still reply here")
  end

  it "restores consent on START and can send the opt-in confirmation" do
    user = create(:user)
    project = user.primary_project
    project.whatsapp_account.update!(phone_number_id: "222", demo_mode: true)
    OptSetting.ensure_for!(project).update!(opt_in_reply_enabled: true)
    Consent.revoke!(project: project, phone_number: "919830001111", reason: "stop")

    Inbox::ApplyInboundMessages.call(inbound_payload(phone_number_id: "222", message_id: "wamid.start", from: "919830001111", body: "START"))

    expect(Consent.find_by(project: project, phone_number: "919830001111").revoked_at).to be_nil
    expect(project.outbound_messages.where(kind: "opt_in_confirmation").count).to eq(1)
  end

  it "does not opt a person out when a sentence merely contains stop" do
    user = create(:user)
    project = user.primary_project
    project.whatsapp_account.update!(phone_number_id: "222")
    Consent.record!(project: project, phone_number: "919830001111", source: "manual_entry", wording: "Desk")

    Inbox::ApplyInboundMessages.call(inbound_payload(phone_number_id: "222", message_id: "wamid.sentence", from: "919830001111", body: "please do not stop"))

    expect(Consent.find_by(project: project, phone_number: "919830001111").revoked_at).to be_nil
  end

  it "shows attributes on Contacts, lets an agent save a value, and fills campaign mappings with a fallback" do
    owner = create(:user)
    project = owner.primary_project
    project.contact_attribute_definitions.create!(key: "city", label: "City", position: 0)
    named = project.contacts.create!(phone_number: "919830001111", name: "Asha")
    named.apply_attribute_values!("city" => "Kolkata")
    blank = project.contacts.create!(phone_number: "919830002222", name: "")
    Consent.record!(project: project, phone_number: named.phone_number, source: "manual_entry", wording: "Desk")
    Consent.record!(project: project, phone_number: blank.phone_number, source: "manual_entry", wording: "Desk")
    template = create(:template, user: owner, project: project, status: "approved")
    agent = add_member(project, "agent")

    sign_in owner
    get contacts_path
    expect(response.body).to include("City")
    expect(response.body).to include("Kolkata")

    post campaigns_path, params: {
      intent: "draft",
      audience_source: "contacts",
      contact_selection: "all_opted_in",
      campaign: { name: "Mapped", template_id: template.id },
      parameter_mappings: {
        "body_1" => { source: "first_name", fallback: "Friend" },
        "body_2" => { source: "attribute:city", fallback: "your city" }
      }
    }
    campaign = project.campaigns.find_by!(name: "Mapped")
    expect(campaign.recipients.find_by(phone_number: named.phone_number).parameters).to include("body_1" => "Asha", "body_2" => "Kolkata")
    expect(campaign.recipients.find_by(phone_number: blank.phone_number).parameters).to include("body_1" => "Friend", "body_2" => "your city")

    sign_in agent
    post switch_project_path(project)
    patch contact_path(named), params: { contact: { tag_names: "vip", attribute_values: { city: "Howrah" } } }
    expect(named.reload.attribute_value("city")).to eq("Howrah")
    expect(named.tags.map(&:name)).to eq([])
  end

  it "lets a manager create a template and launch a campaign, and refuses team changes" do
    owner = create(:user)
    manager = add_member(owner.primary_project, "manager")
    sign_in manager
    post switch_project_path(owner.primary_project)

    post templates_path, params: { template: { name: "manager_launch", language: "en_US", category: "UTILITY", template_type: "TEXT", body: "Hi {{1}}, order {{2}} is ready.", example_values: { body_1: "Asha", body_2: "NW-1" } } }
    template = Template.find_by!(name: "manager_launch")
    template.update!(status: "approved")

    post campaigns_path, params: {
      intent: "launch",
      send_mode: "now",
      audience_text: "919830001111",
      consent_confirmed: "1",
      consent_source_note: "Checkout form",
      campaign: { name: "Manager send", template_id: template.id },
      default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" }
    }
    expect(owner.primary_project.campaigns.find_by(name: "Manager send").status).to eq("running")

    post manage_invites_path, params: { email: "blocked@marquee.test", role: "agent" }
    expect(response).to redirect_to(dashboard_path)
    expect(owner.primary_project.invites.find_by(email: "blocked@marquee.test")).to be_nil
  end

  it "lets an owner invite and assign a role, and refuses Manage for an agent" do
    owner = create(:user)
    agent = add_member(owner.primary_project, "agent")
    sign_in owner

    post manage_invites_path, params: { email: "teammate@marquee.test", role: "agent" }
    expect(owner.primary_project.invites.find_by(email: "teammate@marquee.test")).to be_present
    patch manage_member_path(owner.primary_project.memberships.find_by!(user: agent)), params: { role: "manager" }
    expect(agent.membership_for(owner.primary_project).reload.role).to eq("manager")

    refused = add_member(owner.primary_project, "agent")
    sign_in refused
    post switch_project_path(owner.primary_project)
    get manage_path
    expect(response).to redirect_to(inbox_path)
  end

  it "lets the demo login reach contacts, campaigns, WhatsApp, and Profile after the project backfill" do
    Rails.application.load_seed
    demo = User.find_by!(email: "demo@marquee.test")
    expect(demo.primary_project).to be_present
    expect(demo.primary_project.campaigns.find_by(name: "Saturday pickup reminders")).to be_present
    expect(demo.primary_project.whatsapp_account).to be_present

    post user_session_path, params: { user: { email: "demo@marquee.test", password: "password123" } }
    follow_redirect!

    get contacts_path
    expect(response).to have_http_status(:ok)
    expect(demo.primary_project.contacts.find_by(phone_number: "919830001111")).to be_present
    expect(response.body).to include("919830001111")

    get campaigns_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Saturday pickup reminders")

    get settings_path
    expect(response).to have_http_status(:ok)

    get whatsapp_profile_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Business profile")
  end
end
