require "rails_helper"

RSpec.describe Profiles::Sync do
  let(:user) { create(:user) }
  let(:account) do
    user.whatsapp_account.tap do |record|
      record.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")
    end
  end

  it "loads profile, name, username, and OBA from Meta" do
    client = instance_double(Meta::Client, demo?: false)
    allow(Meta::Client).to receive(:new).and_return(client)
    allow(client).to receive(:business_profile).and_return("data" => [ { "about" => "Hi", "websites" => [ "https://a.example" ], "vertical" => "RETAIL" } ])
    allow(client).to receive(:display_name_status).and_return("verified_name" => "Shop", "name_status" => "APPROVED")
    allow(client).to receive(:username).and_return("username" => "shop.one", "status" => "approved")
    allow(client).to receive(:username_suggestions).and_return("data" => [ { "username_suggestions" => [ "shop" ] } ])
    allow(client).to receive(:official_business_account).and_return("oba_status" => "NOT_STARTED", "status_message" => "Not started")

    result = described_class.call(account)

    expect(result.profile.about).to eq("Hi")
    expect(result.profile.display_name).to eq("Shop")
    expect(result.profile.username).to eq("shop.one")
    expect(result.profile.oba_status).to eq("NOT_STARTED")
    expect(result.notices).to be_empty
  end

  it "keeps the page usable when username and OBA calls fail" do
    client = instance_double(Meta::Client, demo?: false)
    allow(Meta::Client).to receive(:new).and_return(client)
    allow(client).to receive(:business_profile).and_return("data" => [ { "about" => "Hi" } ])
    allow(client).to receive(:display_name_status).and_return("verified_name" => "Shop", "name_status" => "APPROVED")
    allow(client).to receive(:username).and_raise(Meta::Client::Error.new("no username", code: 100))
    allow(client).to receive(:username_suggestions).and_raise(Meta::Client::Error.new("no username", code: 100))
    allow(client).to receive(:official_business_account).and_raise(Meta::Client::Error.new("no oba", code: 100))

    result = described_class.call(account)

    expect(result.profile.about).to eq("Hi")
    expect(result.notices.join).to match(/Username/)
    expect(result.notices.join).to match(/Official Business Account/)
  end
end
