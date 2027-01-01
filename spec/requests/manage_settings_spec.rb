require "rails_helper"

RSpec.describe "Manage settings and teams", type: :request do
  include Devise::Test::IntegrationHelpers

  def add_member(project, role)
    user = create(:user)
    user.memberships.create!(project: project, role: role)
    user
  end

  it "keeps a tag on one project out of another project" do
    owner = create(:user)
    other = create(:user)
    owner.primary_project.tags.create!(name: "vip")
    sign_in other

    get contacts_path

    expect(response.body).not_to include("vip")
  end

  it "lets an owner invite and refuses a manager invite" do
    owner = create(:user)
    manager = add_member(owner.primary_project, "manager")
    sign_in owner

    post manage_invites_path, params: { email: "agent@marquee.test", role: "agent" }
    expect(response).to redirect_to(manage_path(anchor: "team"))
    expect(owner.primary_project.invites.find_by(email: "agent@marquee.test")).to be_present

    sign_in manager
    post switch_project_path(owner.primary_project)
    post manage_invites_path, params: { email: "other@marquee.test", role: "agent" }
    expect(response).to redirect_to(dashboard_path)
    expect(owner.primary_project.invites.find_by(email: "other@marquee.test")).to be_nil
  end

  it "lets an agent edit attributes and refuses campaigns" do
    owner = create(:user)
    project = owner.primary_project
    project.contact_attribute_definitions.create!(key: "city", label: "City")
    contact = project.contacts.create!(phone_number: "919830001111", name: "Asha")
    agent = add_member(project, "agent")
    sign_in agent
    post switch_project_path(project)

    get campaigns_path
    expect(response).to redirect_to(inbox_path)

    patch contact_path(contact), params: { contact: { name: "Changed", first_name: "Asha", last_name: "Menon", attribute_values: { city: "Kolkata" } } }
    expect(contact.reload.first_name).to eq("Asha")
    expect(contact.last_name).to eq("Menon")
    expect(contact.attribute_value("city")).to eq("Kolkata")
  end

  it "sends a live chat reply inside the window" do
    user = create(:user)
    user.whatsapp_account.inbound_messages.create!(wa_message_id: "in-1", from_number: "919830001111", body: "Hello", received_at: Time.current)
    sign_in user

    post inbox_reply_path, params: { number: "919830001111", body: "We are open" }

    expect(response).to redirect_to(inbox_path(number: "919830001111"))
    expect(user.primary_project.outbound_messages.last.body).to eq("We are open")
  end

  it "lists built-in user attributes and refuses a reserved custom key" do
    user = create(:user)
    sign_in user

    get manage_path
    expect(response.body).to include("{$first_name}")
    expect(response.body).to include("{$last_name}")
    expect(response.body).to include("{$number}")

    post manage_attributes_path, params: { key: "first_name", label: "First name" }
    expect(user.primary_project.contact_attribute_definitions.find_by(key: "first_name")).to be_nil
  end

  it "reorders attributes on Manage" do
    user = create(:user)
    project = user.primary_project
    city = project.contact_attribute_definitions.create!(key: "city", label: "City", position: 0)
    area = project.contact_attribute_definitions.create!(key: "area", label: "Area", position: 1)
    sign_in user

    patch move_manage_attribute_path(area), params: { direction: "up" }

    expect(response).to redirect_to(manage_path(anchor: "attributes"))
    expect(project.contact_attribute_definitions.order(:position, :id).map(&:key)).to eq(%w[area city])
    expect(city.reload.position).to eq(1)
  end

  it "creates another project for the signed-in user" do
    user = create(:user)
    sign_in user

    post projects_path, params: { name: "Second desk" }

    expect(response).to redirect_to(dashboard_path)
    expect(user.projects.find_by(name: "Second desk")).to be_present
    expect(user.projects.find_by(name: "Second desk").whatsapp_account).to be_demo_mode
  end
end
