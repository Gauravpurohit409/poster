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

  it "excludes blocked contacts from a contacts audience" do
    user.contacts.create!(phone_number: "919830001111")
    user.contacts.create!(phone_number: "919830002222", blocked_at: Time.current)
    Consent.record!(user: user, phone_number: "919830001111", source: "manual_entry", wording: "Portal")
    Consent.record!(user: user, phone_number: "919830002222", source: "manual_entry", wording: "Portal")

    result = described_class.call(user: user, source: "contacts", contact_selection: "all_opted_in")

    expect(result.recipients.map(&:phone)).to eq([ "919830001111" ])
  end

  it "builds an audience from a tag and a list" do
    tagged = user.contacts.create!(phone_number: "919830001111", name: "Asha")
    listed = user.contacts.create!(phone_number: "919830002222", name: "Rahul")
    blocked = user.contacts.create!(phone_number: "919830003333", name: "Isha", blocked_at: Time.current)
    Consent.record!(user: user, phone_number: tagged.phone_number, source: "manual_entry", wording: "Portal")
    Consent.record!(user: user, phone_number: listed.phone_number, source: "manual_entry", wording: "Portal")
    Consent.record!(user: user, phone_number: blocked.phone_number, source: "manual_entry", wording: "Portal")
    tag = user.tags.create!(name: "vip")
    tagged.tags << tag
    blocked.tags << tag
    list = user.contact_lists.create!(name: "Weekend")
    listed.add_to_list!(list)
    blocked.add_to_list!(list)

    directory = Campaigns::AudienceDirectory.new(user)
    expect(directory.tag_options.map { |option| option[:name] }).to eq([ "vip" ])
    expect(directory.list_options.map { |option| option[:name] }).to eq([ "Weekend" ])

    tag_result = described_class.call(user: user, source: "contacts", contact_selection: "tag", tag_id: tag.id)
    list_result = described_class.call(user: user, source: "contacts", contact_selection: "list", list_id: list.id)

    expect(tag_result.recipients.map(&:phone)).to eq([ "919830001111" ])
    expect(tag_result.opted_out_excluded).to eq(1)
    expect(list_result.recipients.map(&:phone)).to eq([ "919830002222" ])
    expect(list_result.opted_out_excluded).to eq(1)
  end
end
