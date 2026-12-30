require "rails_helper"

RSpec.describe Contacts::Query do
  let(:user) { create(:user) }

  it "paginates and searches by name" do
    12.times do |index|
      user.contacts.create!(name: "Person #{index}", phone_number: "91983000#{format('%04d', index)}")
    end

    result = described_class.call(user: user, params: { q: "Person 1", per: 10, page: 1 })

    expect(result.total).to eq(3)
    expect(result.records.map(&:name)).to include("Person 1", "Person 10", "Person 11")
  end

  it "filters blocked contacts" do
    user.contacts.create!(phone_number: "919830001111")
    blocked = user.contacts.create!(phone_number: "919830002222", blocked_at: Time.current)

    result = described_class.call(user: user, params: { filters: [ { field: "blocked", op: "eq", value: "true" } ].to_json })

    expect(result.records).to eq([ blocked ])
  end
end
