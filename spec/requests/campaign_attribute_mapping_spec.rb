require "rails_helper"

RSpec.describe "Campaign attribute mapping", type: :request do
  include Devise::Test::IntegrationHelpers

  it "maps template variables to built-in and custom user attributes" do
    user = create(:user)
    project = user.primary_project
    project.contact_attribute_definitions.create!(key: "city", label: "City", position: 0)
    contact = project.contacts.create!(first_name: "Asha", last_name: "Menon", phone_number: "919830001111")
    contact.apply_attribute_values!("city" => "Kolkata")
    Consent.record!(project: project, phone_number: contact.phone_number, source: "manual_entry", wording: "Desk")
    template = create(:template, user: user, project: project, status: "approved", body: "Hi {{1}} {{2}}, the festive hamper is ready in {{3}}.", example_values: { "body_1" => "Asha", "body_2" => "Menon", "body_3" => "Kolkata" })
    sign_in user

    get new_campaign_path(template_id: template.id)
    expect(response.body).to include("{$first_name}")
    expect(response.body).to include("{$last_name}")
    expect(response.body).to include("{$number}")
    expect(response.body).to include("{$city}")
    expect(response.body).not_to include("Contact name")

    post campaigns_path, params: {
      intent: "draft",
      audience_source: "contacts",
      contact_selection: "all_opted_in",
      campaign: { name: "Mapped names", template_id: template.id },
      parameter_mappings: {
        "body_1" => { source: "first_name", fallback: "Friend" },
        "body_2" => { source: "last_name", fallback: "there" },
        "body_3" => { source: "attribute:city", fallback: "town" }
      }
    }

    campaign = project.campaigns.find_by!(name: "Mapped names")
    expect(campaign.recipients.find_by(phone_number: contact.phone_number).parameters).to include(
      "body_1" => "Asha",
      "body_2" => "Menon",
      "body_3" => "Kolkata"
    )
  end
end
