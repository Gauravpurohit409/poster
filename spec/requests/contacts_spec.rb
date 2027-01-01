require "rails_helper"

RSpec.describe "Contacts", type: :request do
  include Devise::Test::IntegrationHelpers

  def csv_file(contents)
    file = Tempfile.new([ "contacts", ".csv" ])
    file.write(contents)
    file.rewind
    Rack::Test::UploadedFile.new(file.path, "text/csv")
  end

  it "sends a signed-out visitor to sign in" do
    get new_contact_path

    expect(response).to redirect_to(new_user_session_path)
  end

  it "offers Add contact on an empty Contacts page" do
    sign_in create(:user)

    get contacts_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("No contacts yet")
    expect(response.body).to include("Add contact")
    expect(response.body).to include("Add a contact by hand")
  end

  it "redirects the old Contacts inbox view to the contacts table" do
    sign_in create(:user)

    get inbox_path(view: "contacts")

    expect(response).to redirect_to(contacts_path)
  end

  it "saves a contact on the signed-in workspace and lists it" do
    user = create(:user)
    other = create(:user)
    sign_in user

    post contacts_path, params: { contact: { first_name: "Asha", last_name: "Menon", phone_number: "+91 98300 01111", source: "website_form", tag_names: "vip, weekend" } }

    expect(response).to redirect_to(contacts_path)
    contact = user.contacts.find_by!(phone_number: "919830001111")
    expect(contact.first_name).to eq("Asha")
    expect(contact.last_name).to eq("Menon")
    expect(contact.name).to eq("Asha Menon")
    expect(contact.source).to eq("website_form")
    expect(contact.tags.map(&:name)).to match_array(%w[vip weekend])
    expect(other.contacts).to be_empty

    follow_redirect!
    expect(response.body).to include("Asha Menon")
    expect(response.body).to include("919830001111")
    expect(response.body).to include("Website form")
    expect(response.body).to include("vip")
    expect(response.body).to include("Showing 1 of 1 contacts")
    expect(response.body).not_to include("No contacts yet")
  end

  it "requires an opt-in source" do
    user = create(:user)
    sign_in user

    post contacts_path, params: { contact: { name: "Asha Menon", phone_number: "919830001111", source: "" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Source is required")
    expect(Contact.where(user: user)).to be_empty
  end

  it "shows a validation error for an invalid phone number" do
    user = create(:user)
    sign_in user

    post contacts_path, params: { contact: { name: "Asha Menon", phone_number: "123", source: "website_form" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Phone number is not a phone number with a country code")
    expect(Contact.where(user: user)).to be_empty
  end

  it "shows a validation error for a duplicate phone number" do
    user = create(:user)
    user.contacts.create!(name: "Asha Menon", phone_number: "919830001111")
    sign_in user

    post contacts_path, params: { contact: { name: "Asha again", phone_number: "+91 98300 01111", source: "website_form" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Phone number is already on this project")
    expect(user.contacts.count).to eq(1)
  end

  it "filters contacts by tag" do
    user = create(:user)
    tagged = user.contacts.create!(name: "Asha Menon", phone_number: "919830001111")
    tagged.apply_tag_names!("vip")
    user.contacts.create!(name: "Rahul", phone_number: "919830002222")
    sign_in user

    get contacts_path, params: { filters: [ { field: "tags", op: "includes", value: "vip" } ].to_json }

    expect(response.body).to include("Asha Menon")
    expect(response.body).not_to include("Rahul")
  end

  it "creates a list, adds members, and imports into it" do
    user = create(:user)
    contact = user.contacts.create!(name: "Asha Menon", phone_number: "919830001111")
    sign_in user

    post contact_lists_path, params: { contact_list: { name: "Weekend buyers" } }
    expect(response).to redirect_to(contacts_path)
    list = user.contact_lists.find_by!(name: "Weekend buyers")

    post bulk_contacts_path, params: { bulk_action: "add_to_list", list_id: list.id, contact_ids: [ contact.id ] }
    expect(list.contacts).to include(contact)

    patch contact_list_path(list), params: { contact_list: { name: "Saturday buyers" } }
    expect(list.reload.name).to eq("Saturday buyers")

    post import_contact_list_path(list), params: { file: csv_file("phone,name\n919830003333,Isha\n") }
    expect(list.contacts.map(&:phone_number)).to include("919830003333")
  end

  it "imports and exports contacts for the signed-in workspace" do
    user = create(:user)
    sign_in user

    post import_contacts_path, params: { file: csv_file("phone,name,tags,source,city\n919830001111,Asha Menon,vip,website_form,Kolkata\n") }
    expect(response).to redirect_to(contacts_path)
    contact = user.contacts.find_by!(phone_number: "919830001111")
    expect(contact.tags.map(&:name)).to eq([ "vip" ])
    expect(contact.contact_attributes.find_by(key: "city").value).to eq("Kolkata")
    expect(contact.first_name).to eq("Asha")
    expect(contact.last_name).to eq("Menon")

    get export_contacts_path
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/csv")
    expect(response.body).to include("919830001111")
    expect(response.body).to include("Asha Menon")
    expect(response.body).to include("first_name")
  end

  it "opens the campaign wizard with a selection and excludes opted-out and blocked contacts" do
    user = create(:user)
    keep = user.contacts.create!(name: "Asha Menon", phone_number: "919830001111")
    stopped = user.contacts.create!(name: "Rahul", phone_number: "919830002222")
    blocked = user.contacts.create!(name: "Isha", phone_number: "919830003333", blocked_at: Time.current)
    Consent.record!(user: user, phone_number: keep.phone_number, source: "website_form", wording: "Form")
    Consent.revoke!(user: user, phone_number: stopped.phone_number, reason: "stop")
    create(:template, user: user, status: "approved")
    sign_in user

    post broadcast_contacts_path, params: { contact_ids: [ keep.id, stopped.id, blocked.id ] }

    expect(response).to redirect_to(new_campaign_path)
    follow_redirect!
    audience = response.body[/<textarea[^>]*id="audience_text"[^>]*>(.*?)<\/textarea>/m, 1]
    expect(audience).to include("919830001111")
    expect(audience).not_to include("919830002222")
    expect(audience).not_to include("919830003333")
    expect(response.body).to include("opted-out or blocked")
  end

  it "shows first name and last name on the add contact form" do
    sign_in create(:user)

    get new_contact_path

    expect(response.body).to include("First name")
    expect(response.body).to include("Last name")
    expect(response.body).not_to include(">Name<")
  end

  it "blocks selected contacts" do
    user = create(:user)
    contact = user.contacts.create!(phone_number: "919830001111")
    sign_in user

    post bulk_contacts_path, params: { bulk_action: "block", contact_ids: [ contact.id ] }

    expect(contact.reload).to be_blocked
  end
end
