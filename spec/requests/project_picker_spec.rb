require "rails_helper"

RSpec.describe "Project picker", type: :request do
  include Devise::Test::IntegrationHelpers

  def add_project(user, name:, role: "owner")
    project = Project.create!(name: name)
    user.memberships.create!(project: project, role: role)
    project.ensure_defaults!
    project
  end

  it "sends a login with one project straight to the dashboard" do
    user = create(:user)

    post user_session_path, params: { user: { email: user.email, password: "password123" } }

    expect(response).to redirect_to(dashboard_path)
  end

  it "sends a login with more than one project to the picker" do
    user = create(:user)
    add_project(user, name: "Second desk")

    post user_session_path, params: { user: { email: user.email, password: "password123" } }

    expect(response).to redirect_to(projects_path)
    follow_redirect!
    expect(response.body).to include("Choose a project")
    expect(response.body).to include(user.primary_project.name)
    expect(response.body).to include("Second desk")
    expect(response.body).to include("Create a new project")
    expect(response.body).to include("Sign out")
    expect(response.body).to include("cursor-pointer")
    expect(response.body).not_to include("Live Chat")
    expect(response.body).not_to include("All projects")
  end

  it "shows project details and hides projects the user does not belong to" do
    owner = create(:user, company: "Northwind Grocery")
    first = owner.primary_project
    first.update!(name: "Northwind Grocery")
    first.whatsapp_account.update!(display_phone: "+91 33 4000 2210")
    first.contacts.create!(phone_number: "919830001111", name: "Asha")
    template = create(:template, user: owner, project: first, status: "approved")
    first.campaigns.create!(name: "Pickup", template: template, status: "draft")
    first.whatsapp_account.inbound_messages.create!(wa_message_id: "in-1", from_number: "919830001111", body: "Hello", received_at: Time.current)

    second = add_project(owner, name: "Harbor Cafe")
    second.whatsapp_account.update!(demo_mode: false, waba_id: "waba-harbor", phone_number_id: "phone-harbor", access_token: "tok", display_phone: "+91 33 4000 9999")

    stranger = create(:user, company: "Secret Desk")
    stranger.primary_project.update!(name: "Secret Desk")

    sign_in owner
    get projects_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Northwind Grocery")
    expect(response.body).to include("Harbor Cafe")
    expect(response.body).to include("owner")
    expect(response.body).to include("Demo")
    expect(response.body).to include("+91 33 4000 2210")
    expect(response.body).to include("Connected")
    expect(response.body).to include("+91 33 4000 9999")
    expect(response.body).to include("Contacts")
    expect(response.body).to include("Campaigns")
    expect(response.body).to include("Replies")
    expect(response.body).not_to include("Secret Desk")
  end

  it "lets a manager and an agent see only the projects they belong to" do
    host = create(:user, company: "Host Desk")
    host.primary_project.update!(name: "Host Desk")
    other = create(:user, company: "Other Desk")
    other.primary_project.update!(name: "Other Desk")
    hidden = create(:user, company: "Hidden Desk")
    hidden.primary_project.update!(name: "Hidden Desk")

    manager = create(:user, company: "Manager Home")
    manager.primary_project.update!(name: "Manager Home")
    manager.memberships.create!(project: host.primary_project, role: "manager")

    agent = create(:user, company: "Agent Home")
    agent.primary_project.update!(name: "Agent Home")
    agent.memberships.create!(project: other.primary_project, role: "agent")

    sign_in manager
    get projects_path
    expect(response.body).to include("Manager Home")
    expect(response.body).to include("Host Desk")
    expect(response.body).to include("manager")
    expect(response.body).not_to include("Other Desk")
    expect(response.body).not_to include("Hidden Desk")
    expect(response.body).not_to include("Agent Home")

    sign_in agent
    get projects_path
    expect(response.body).to include("Agent Home")
    expect(response.body).to include("Other Desk")
    expect(response.body).to include("agent")
    expect(response.body).not_to include("Host Desk")
    expect(response.body).not_to include("Hidden Desk")
    expect(response.body).not_to include("Manager Home")
  end

  it "opens the chosen project's dashboard from a card" do
    user = create(:user)
    first = user.primary_project
    first.update!(name: "First desk")
    first.contacts.create!(phone_number: "919830001111", name: "First contact")
    second = add_project(user, name: "Second desk")
    second.contacts.create!(phone_number: "919830002222", name: "Second contact")

    sign_in user
    post switch_project_path(second)

    expect(response).to redirect_to(dashboard_path)
    follow_redirect!
    expect(response.body).to include("Second desk")
    expect(response.body).to include("Live Chat")
    expect(response.body).to include("All projects")
    expect(response.body).not_to include("First desk")

    get contacts_path
    expect(response.body).to include("Second contact")
    expect(response.body).not_to include("First contact")
  end

  it "opens Live Chat when an agent picks a project" do
    owner = create(:user)
    agent = create(:user)
    agent.memberships.create!(project: owner.primary_project, role: "agent")

    post user_session_path, params: { user: { email: agent.email, password: "password123" } }
    expect(response).to redirect_to(projects_path)

    post switch_project_path(owner.primary_project)
    expect(response).to redirect_to(inbox_path)
  end

  it "adds a project from the picker and opens that dashboard" do
    user = create(:user)
    add_project(user, name: "Second desk")
    sign_in user

    post projects_path, params: { name: "Third desk" }

    expect(response).to redirect_to(dashboard_path)
    expect(user.projects.find_by(name: "Third desk")).to be_present
    follow_redirect!
    expect(response.body).to include("Third desk")
  end
end
