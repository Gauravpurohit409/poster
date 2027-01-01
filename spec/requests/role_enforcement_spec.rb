require "rails_helper"

RSpec.describe "Role enforcement", type: :request do
  include Devise::Test::IntegrationHelpers

  def add_member(project, role)
    user = create(:user)
    user.memberships.create!(project: project, role: role)
    user
  end

  def sign_in_on(user, project)
    sign_in user
    post switch_project_path(project)
  end

  let(:owner) { create(:user) }
  let(:project) { owner.primary_project }
  let(:manager) { add_member(project, "manager") }
  let(:agent) { add_member(project, "agent") }
  let(:template) { create(:template, user: owner, project: project, status: "approved") }
  let(:contact) { project.contacts.create!(phone_number: "919830001111", name: "Asha") }

  it "refuses agent access on every manager and owner controller" do
    contact
    sign_in_on agent, project

    {
      dashboard_path => :get,
      settings_path => :get,
      whatsapp_profile_path => :get,
      templates_path => :get,
      new_template_path => :get,
      campaigns_path => :get,
      new_campaign_path => :get,
      manage_path => :get,
      new_contact_path => :get,
      import_contacts_path => :get,
      export_contacts_path => :get
    }.each do |path, verb|
      public_send(verb, path)
      expect(response).to redirect_to(inbox_path), "#{verb.upcase} #{path} should refuse an agent"
    end

    post contacts_path, params: { contact: { phone_number: "919830009999", name: "Nope", source: "manual_entry" } }
    expect(response).to redirect_to(inbox_path)
    post import_contacts_path
    expect(response).to redirect_to(inbox_path)
    post bulk_contacts_path, params: { bulk_action: "block", contact_ids: [ contact.id ] }
    expect(response).to redirect_to(inbox_path)
    post broadcast_contacts_path, params: { contact_ids: [ contact.id ] }
    expect(response).to redirect_to(inbox_path)
    post templates_path, params: { template: { name: "agent_tpl", language: "en_US", category: "UTILITY", body: "Hi {{1}}" } }
    expect(response).to redirect_to(inbox_path)
    post campaigns_path, params: { campaign: { name: "Nope", template_id: template.id } }
    expect(response).to redirect_to(inbox_path)
    post launch_campaign_path(project.campaigns.create!(name: "Draft", template: template, status: "draft"))
    expect(response).to redirect_to(inbox_path)
    patch manage_opt_settings_path, params: { opt_setting: { opt_out_reply_enabled: "0" } }
    expect(response).to redirect_to(inbox_path)
    post manage_tags_path, params: { name: "vip" }
    expect(response).to redirect_to(inbox_path)
    post manage_lists_path, params: { name: "Weekend" }
    expect(response).to redirect_to(inbox_path)
    post manage_attributes_path, params: { key: "city", label: "City" }
    expect(response).to redirect_to(inbox_path)
    post manage_invites_path, params: { email: "x@marquee.test", role: "agent" }
    expect(response).to redirect_to(inbox_path)
    patch manage_member_path(project.memberships.find_by!(user: agent)), params: { role: "manager" }
    expect(response).to redirect_to(inbox_path)
    delete manage_member_path(project.memberships.find_by!(user: manager))
    expect(response).to redirect_to(inbox_path)
    post contact_lists_path, params: { name: "Nope" }
    expect(response).to redirect_to(inbox_path)
    patch settings_path, params: { whatsapp_account: { demo_mode: "1" } }
    expect(response).to redirect_to(inbox_path)
    patch whatsapp_profile_path, params: { field: "about", value: "Nope" }
    expect(response).to redirect_to(inbox_path)
    delete project_path(project)
    expect(response).to redirect_to(inbox_path)

    expect(project.contacts.find_by(phone_number: "919830009999")).to be_nil
    expect(project.templates.find_by(name: "agent_tpl")).to be_nil
    expect(project.invites.find_by(email: "x@marquee.test")).to be_nil
    expect(Project.find_by(id: project.id)).to be_present
  end

  it "lets an agent open Live Chat and Contacts, save an attribute, and refuses tag changes" do
    project.contact_attribute_definitions.create!(key: "city", label: "City", position: 0)
    project.tags.create!(name: "vip")
    contact
    project.whatsapp_account.inbound_messages.create!(wa_message_id: "in-agent", from_number: contact.phone_number, body: "Hello", received_at: Time.current)
    sign_in_on agent, project

    get inbox_path
    expect(response).to have_http_status(:ok)
    get contacts_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("City")
    expect(response.body).not_to include("Manage tags")
    get edit_contact_path(contact)
    expect(response.body).to include("City")
    expect(response.body).not_to include("Tags")

    patch contact_path(contact), params: { contact: { name: "Changed", tag_names: "vip", attribute_values: { city: "Kolkata" } } }
    expect(contact.reload.name).to eq("Asha")
    expect(contact.tags.map(&:name)).to eq([])
    expect(contact.attribute_value("city")).to eq("Kolkata")

    post inbox_reply_path, params: { number: contact.phone_number, body: "We are open" }
    expect(response).to redirect_to(inbox_path(number: contact.phone_number))
    expect(project.outbound_messages.last.body).to eq("We are open")
  end

  it "lets a manager use workspace screens and refuses owner-only team and project writes" do
    contact
    sign_in_on manager, project

    [ dashboard_path, settings_path, whatsapp_profile_path, templates_path, campaigns_path, manage_path, contacts_path ].each do |path|
      get path
      expect(response).to have_http_status(:ok), "GET #{path} should open for a manager"
    end

    post templates_path, params: { template: { name: "manager_ready", language: "en_US", category: "UTILITY", template_type: "TEXT", body: "Hi {{1}}, your order is ready.", example_values: { body_1: "Asha" } } }
    expect(response).to redirect_to(Template.find_by!(name: "manager_ready"))

    post manage_tags_path, params: { name: "priority" }
    expect(project.tags.find_by(name: "priority")).to be_present
    post manage_invites_path, params: { email: "new@marquee.test", role: "agent" }
    expect(response).to redirect_to(dashboard_path)
    expect(project.invites.find_by(email: "new@marquee.test")).to be_nil
    patch manage_member_path(project.memberships.find_by!(user: agent)), params: { role: "manager" }
    expect(response).to redirect_to(dashboard_path)
    expect(agent.membership_for(project).role).to eq("agent")
    delete manage_member_path(project.memberships.find_by!(user: agent))
    expect(response).to redirect_to(dashboard_path)
    expect(project.memberships.find_by(user: agent)).to be_present
    delete project_path(project)
    expect(response).to redirect_to(dashboard_path)
    expect(Project.find_by(id: project.id)).to be_present
  end

  it "lets an owner invite, assign a role, and delete the project" do
    sign_in owner

    post manage_invites_path, params: { email: "owner-invite@marquee.test", role: "manager" }
    expect(project.invites.find_by(email: "owner-invite@marquee.test")).to be_present

    patch manage_member_path(project.memberships.find_by!(user: agent)), params: { role: "manager" }
    expect(agent.membership_for(project).reload.role).to eq("manager")

    delete project_path(project)
    expect(response).to redirect_to(dashboard_path)
    expect(Project.find_by(id: project.id)).to be_nil
  end
end
