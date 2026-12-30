require "rails_helper"

RSpec.describe Contacts::Sendable do
  let(:user) { create(:user) }

  it "excludes opted-out and blocked numbers" do
    user.contacts.create!(phone_number: "919830001111")
    user.contacts.create!(phone_number: "919830002222", blocked_at: Time.current)
    Consent.revoke!(user: user, phone_number: "919830003333", reason: "stop")

    expect(described_class.filter(user: user, phone_numbers: %w[919830001111 919830002222 919830003333])).to eq([ "919830001111" ])
  end
end
