require "rails_helper"

RSpec.describe Campaigns::AudienceExclusion do
  let(:user) { create(:user) }

  it "keeps sendable numbers and drops opted-out and blocked ones" do
    Consent.revoke!(user: user, phone_number: "919830001111", reason: "stop")
    user.contacts.create!(phone_number: "919830002222", blocked_at: Time.current)
    rows = [
      Campaigns::AudienceParser::Row.new(phone: "919830001111", parameters: {}),
      Campaigns::AudienceParser::Row.new(phone: "919830002222", parameters: {}),
      Campaigns::AudienceParser::Row.new(phone: "919830003333", parameters: {})
    ]

    result = described_class.call(user: user, rows: rows)

    expect(result.kept.map(&:phone)).to eq([ "919830003333" ])
    expect(result.excluded.map(&:phone)).to eq(%w[919830001111 919830002222])
  end
end
