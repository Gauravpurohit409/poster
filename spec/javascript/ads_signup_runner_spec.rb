require "rails_helper"
require "open3"

RSpec.describe "Ads signup browser behavior" do
  it "submits only what Meta sent, once, and only from facebook.com" do
    output, status = Open3.capture2e(
      "node",
      "--import", Rails.root.join("spec/javascript/register-hooks.mjs").to_s,
      "--test", Rails.root.join("spec/javascript/ads_signup_controller.test.mjs").to_s
    )

    expect(status).to be_success, output
  end
end
