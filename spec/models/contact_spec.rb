require "rails_helper"

RSpec.describe Contact, type: :model do
  let(:user) { create(:user) }

  it "stores a normalized phone number and an optional name" do
    contact = user.contacts.create!(name: "  Asha Menon  ", phone_number: "+91 98300 01111")

    expect(contact.phone_number).to eq("919830001111")
    expect(contact.name).to eq("Asha Menon")
    expect(contact.first_name).to eq("Asha")
    expect(contact.last_name).to eq("Menon")
  end

  it "stores first name and last name as separate fields" do
    contact = user.contacts.create!(first_name: "  Asha  ", last_name: " Menon ", phone_number: "919830001111")

    expect(contact.first_name).to eq("Asha")
    expect(contact.last_name).to eq("Menon")
    expect(contact.name).to eq("Asha Menon")
    expect(contact.attribute_value("first_name")).to eq("Asha")
    expect(contact.attribute_value("number")).to eq("919830001111")
  end

  it "requires a phone number" do
    contact = user.contacts.new(name: "Asha Menon", phone_number: "")

    expect(contact).not_to be_valid
    expect(contact.errors[:phone_number]).to include("can't be blank")
  end

  it "rejects a number that is too short" do
    contact = user.contacts.new(phone_number: "12345")

    expect(contact).not_to be_valid
    expect(contact.errors[:phone_number]).to include("is not a phone number with a country code")
  end

  it "rejects the same number twice on one workspace" do
    user.contacts.create!(phone_number: "919830001111")
    duplicate = user.contacts.new(phone_number: "+91 98300 01111")

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:phone_number]).to include("is already on this project")
  end

  it "lets two workspaces keep the same number" do
    other = create(:user)
    user.contacts.create!(phone_number: "919830001111")
    contact = other.contacts.new(phone_number: "919830001111")

    expect(contact).to be_valid
  end
end
