require "rails_helper"

RSpec.describe Profiles::Updater do
  let(:user) { create(:user) }
  let(:account) { user.whatsapp_account }
  let(:profile) { WhatsappProfile.ensure_for(account) }

  before { profile }

  it "saves about text in demo mode" do
    result = described_class.update_field(account, "about", "Open until 9.")

    expect(result).to be_ok
    expect(profile.reload.about).to eq("Open until 9.")
  end

  it "rejects an empty about" do
    result = described_class.update_field(account, "about", "  ")

    expect(result).not_to be_ok
    expect(result.message).to match(/cannot be empty/)
  end

  it "rejects a website without http" do
    result = described_class.update_field(account, "websites", [ "northwind.example" ])

    expect(result).not_to be_ok
    expect(result.message).to match(/http/)
  end

  it "stores a jpeg profile picture in demo mode" do
    result = described_class.update_picture(account, MediaFiles.upload(:jpg))

    expect(result).to be_ok
    expect(profile.reload.profile_picture).to be_attached
  end

  it "submits a display name for demo review" do
    result = described_class.update_display_name(account, "Northwind Market")

    expect(result).to be_ok
    expect(profile.reload.new_display_name).to eq("Northwind Market")
    expect(profile.new_name_status).to eq("PENDING_REVIEW")
  end

  it "refuses a display name change when OBA is approved" do
    profile.update!(oba_status: "APPROVED")

    result = described_class.update_display_name(account, "New Name")

    expect(result).not_to be_ok
    expect(result.message).to match(/Meta support/)
  end

  it "asks for confirmation before transferring a demo username" do
    result = described_class.update_username(account, "taken.shop")

    expect(result.transfer_required).to be(true)
    expect(profile.reload.username).not_to eq("taken.shop")
  end

  it "transfers a demo username after confirmation" do
    result = described_class.update_username(account, "taken.shop", force_transfer: true)

    expect(result).to be_ok
    expect(profile.reload.username).to eq("taken.shop")
  end

  it "removes a username" do
    described_class.delete_username(account)

    expect(profile.reload.username).to be_nil
  end

  it "marks reconnect when Meta rejects the token" do
    account.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")
    allow_any_instance_of(Meta::Client).to receive(:update_business_profile).and_raise(
      Meta::Client::Error.new("Invalid token", code: 190)
    )

    result = described_class.update_field(account, "about", "Still open.")

    expect(result).not_to be_ok
    expect(account.reload.reconnect_required).to be(true)
  end
end
