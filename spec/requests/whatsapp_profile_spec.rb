require "rails_helper"

RSpec.describe "WhatsApp profile", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { create(:user) }
  let(:account) { user.whatsapp_account }

  before { sign_in user }

  it "shows the customer-facing profile" do
    get whatsapp_profile_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Business profile")
    expect(response.body).to include("Edit photo")
    expect(response.body).to include(WhatsappProfile.ensure_for(account).about)
  end

  it "updates about from the profile view" do
    patch whatsapp_profile_path, params: { field: "about", value: "Order by noon." }

    expect(response).to redirect_to(whatsapp_profile_path)
    expect(WhatsappProfile.ensure_for(account.reload).about).to eq("Order by noon.")
  end

  it "returns a validation error for a blank about" do
    patch whatsapp_profile_path, params: { field: "about", value: "" }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("About cannot be empty")
  end

  it "returns the validation error in a turbo stream so the dialog can show it" do
    patch whatsapp_profile_path,
      params: { field: "about", value: "" },
      headers: { "Accept" => "text/vnd.turbo-stream.html" }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    expect(response.body).to include("About cannot be empty")
    expect(response.body).to include("whatsapp_profile")
  end

  it "does not leak another desk's profile" do
    other = create(:user)
    WhatsappProfile.ensure_for(other.whatsapp_account).update!(about: "Secret shop")

    get whatsapp_profile_path

    expect(response.body).not_to include("Secret shop")
  end

  it "requires sign-in" do
    sign_out user
    get whatsapp_profile_path

    expect(response).to redirect_to(new_user_session_path)
  end
end
