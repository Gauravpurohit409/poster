require "rails_helper"

RSpec.describe Campaigns::AudienceBuilder do
  let(:user) { create(:user) }

  it "builds a contacts audience from opted-in numbers and skips consent" do
    Consent.record!(user: user, phone_number: "919830001111", source: "manual_entry", wording: "Portal")
    Consent.revoke!(user: user, phone_number: "919830002222", reason: "stop")

    result = described_class.call(user: user, source: "contacts", contact_selection: "all_opted_in")

    expect(result.recipients.map(&:phone)).to eq([ "919830001111" ])
    expect(result.needs_consent).to be(false)
    expect(result.opted_out_excluded).to eq(0)
  end

  it "excludes opted-out numbers from a pasted audience" do
    Consent.revoke!(user: user, phone_number: "919830001111", reason: "stop")

    result = described_class.call(user: user, source: "paste", text: "919830001111\n919830002222\n919830002222\nbad")

    expect(result.recipients.map(&:phone)).to eq([ "919830002222" ])
    expect(result.duplicates_removed).to eq(1)
    expect(result.invalid_numbers).to eq([ "bad" ])
    expect(result.opted_out_excluded).to eq(1)
    expect(result.needs_consent).to be(true)
  end

  it "leaves a tag and list extension point that returns no phones yet" do
    directory = Campaigns::AudienceDirectory.new(user)

    expect(directory.tag_options).to eq([])
    expect(directory.list_options).to eq([])
    expect(directory.from_tag(1)).to eq([])
    expect(directory.from_list(1)).to eq([])
    expect(described_class.call(user: user, source: "contacts", contact_selection: "tag", tag_id: 1).recipients).to eq([])
  end
end
