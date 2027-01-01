require "rails_helper"

RSpec.describe "Campaign wizard", type: :system do
  let(:user) { create(:user) }
  let!(:utility) { create(:template, user: user, status: "approved", name: "order_ready", category: "UTILITY") }
  let!(:marketing) { create(:template, user: user, status: "approved", name: "festive_offer", category: "MARKETING", footer_text: "Reply STOP to opt out", body: "Hello {{1}}, the festive hamper is ready for pickup.") }

  before { login_as(user, scope: :user) }

  it "filters templates, previews the audience, and saves a draft" do
    visit new_campaign_path

    expect(page).to have_field("Search templates")
    expect(page).to have_css("[data-testid='template-preview']")
    expect(page).to have_text("{$first_name}")
    fill_in "Search templates", with: "festive"
    expect(page).to have_link("festive_offer")
    expect(page).to have_no_link("order_ready")

    fill_in "Search templates", with: ""
    click_button "Utility"
    expect(page).to have_link("order_ready")
    expect(page).to have_no_link("festive_offer")

    click_link "order_ready"
    click_button "Continue to audience"
    page.execute_script(<<~JS)
      const field = document.querySelector("[name='audience_text']")
      field.value = "919830001111\\n919830001111\\nbad"
      field.dispatchEvent(new Event("input", { bubbles: true }))
    JS
    check "Everyone on this list agreed to receive WhatsApp messages from us"
    fill_in "consent_source_note", with: "Checkout form"

    within("[data-testid='audience-summary']") do
      expect(page).to have_css("[data-campaign-wizard-target='summaryTotal']", text: "1")
      expect(page).to have_css("[data-campaign-wizard-target='summaryDuplicates']", text: "1")
      expect(page).to have_css("[data-campaign-wizard-target='summaryInvalid']", text: "1")
    end

    click_button "Continue to review"
    expect(page).to have_text(/estimated cost/i)
    expect(page).to have_text("$0.0039 estimate")
    click_button "Continue to launch"
    expect(page).to have_text(/send now/i)
    expect(page).to have_text(Time.zone.name)
    click_button "Save draft"

    expect(page).to have_text("Campaign saved as a draft")
    expect(Campaign.last.recipients.map(&:phone_number)).to eq([ "919830001111" ])
  end
end
