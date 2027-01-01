require "rails_helper"

RSpec.describe Contacts::Sendable do
  let(:user) { create(:user) }

  it "excludes opted-out and blocked numbers" do
    user.contacts.create!(phone_number: "919830001111")
    user.contacts.create!(phone_number: "919830002222", blocked_at: Time.current)
    Consent.revoke!(user: user, phone_number: "919830003333", reason: "stop")

    expect(described_class.filter(user: user, phone_numbers: %w[919830001111 919830002222 919830003333])).to eq([ "919830001111" ])
  end

  it "still excludes a number after the phone was deleted and only the opt-out hash remains" do
    Consent.revoke!(user: user, phone_number: "919830001111", reason: "stop")
    Privacy::ErasePhone.call(user: user, phone_number: "919830001111")

    expect(described_class.excluded?(user: user, phone_number: "919830001111")).to be(true)
  end
end
