require "rails_helper"

RSpec.describe "Contacts", type: :request do
  include Devise::Test::IntegrationHelpers

  it "sends a signed-out visitor to sign in" do
    get new_contact_path

    expect(response).to redirect_to(new_user_session_path)
  end

  it "offers Add contact on an empty Contacts page" do
    sign_in create(:user)

    get inbox_path(view: "contacts")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("No contacts yet")
    expect(response.body).to include("Add contact")
    expect(response.body).to include("Add a contact by hand")
  end

  it "saves a contact on the signed-in workspace and lists it" do
    user = create(:user)
    other = create(:user)
    sign_in user

    post contacts_path, params: { contact: { name: "Asha Menon", phone_number: "+91 98300 01111" } }

    expect(response).to redirect_to(inbox_path(view: "contacts"))
    contact = user.contacts.find_by!(phone_number: "919830001111")
    expect(contact.name).to eq("Asha Menon")
    expect(other.contacts).to be_empty

    follow_redirect!
    expect(response.body).to include("Asha Menon")
    expect(response.body).to include("919830001111")
    expect(response.body).to include("Added by hand")
    expect(response.body).not_to include("No contacts yet")
  end

  it "shows a validation error for an invalid phone number" do
    user = create(:user)
    sign_in user

    post contacts_path, params: { contact: { name: "Asha Menon", phone_number: "123" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Phone number is not a phone number with a country code")
    expect(Contact.where(user: user)).to be_empty
  end

  it "shows a validation error for a duplicate phone number" do
    user = create(:user)
    user.contacts.create!(name: "Asha Menon", phone_number: "919830001111")
    sign_in user

    post contacts_path, params: { contact: { name: "Asha again", phone_number: "+91 98300 01111" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Phone number is already on this workspace")
    expect(user.contacts.count).to eq(1)
  end
end
