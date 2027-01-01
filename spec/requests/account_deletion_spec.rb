require "rails_helper"

RSpec.describe "Account deletion", type: :request do
  include Devise::Test::IntegrationHelpers

  it "refuses to delete the login of a last owner" do
    user = create(:user)
    template = create(:template, user: user, status: "approved")
    campaign = user.campaigns.create!(template: template, name: "Pickup", default_parameters: { "body_1" => "Asha", "body_2" => "NW-1" })
    campaign.recipients.create!(phone_number: "919830001111")
    Consent.record!(user: user, phone_number: "919830001111", source: "manual_entry", wording: "Desk")
    sign_in user

    delete user_registration_path

    expect(response).to redirect_to(edit_user_registration_path)
    expect(User.find_by(id: user.id)).to be_present
    expect(Template.where(user_id: user.id)).to be_present
    expect(Campaign.where(user_id: user.id)).to be_present
  end

  it "deletes a login that is not the last owner and leaves the project" do
    owner = create(:user)
    other_owner = create(:user)
    project = owner.primary_project
    project.memberships.create!(user: other_owner, role: "owner")
    template = create(:template, user: owner, status: "approved")
    sign_in owner

    delete user_registration_path

    expect(response).to redirect_to(root_path)
    expect(User.find_by(id: owner.id)).to be_nil
    expect(Project.find_by(id: project.id)).to be_present
    expect(Template.find_by(id: template.id)).to be_present
    expect(template.reload.user_id).to eq(other_owner.id)
  end

  it "disconnects a live desk when the last owner deletes the project" do
    user = create(:user)
    project_id = user.primary_project.id
    user.whatsapp_account.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")
    expect(Meta::EmbeddedSignup).to receive(:disconnect).once.and_raise(StandardError, "down")
    sign_in user

    delete project_path(project_id)

    expect(response).to redirect_to(dashboard_path)
    expect(Project.find_by(id: project_id)).to be_nil
  end

  it "does not call Meta for a demo desk" do
    user = create(:user)
    project_id = user.primary_project.id
    expect(Meta::EmbeddedSignup).not_to receive(:disconnect)
    sign_in user

    delete project_path(project_id)

    expect(Project.find_by(id: project_id)).to be_nil
  end

  it "offers account deletion on the account page" do
    sign_in create(:user)

    get edit_user_registration_path

    expect(response.body).to include("Delete my account")
  end
end
