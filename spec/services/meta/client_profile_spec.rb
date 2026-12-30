require "rails_helper"

RSpec.describe Meta::Client, "business profile" do
  let(:user) { create(:user) }
  let(:account) do
    user.whatsapp_account.tap do |record|
      record.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")
    end
  end
  let(:client) { described_class.new(account) }

  it "reads the business profile through the GET helper" do
    stubs = stub_graph_client do |stub|
      stub.get("/test/222/whatsapp_business_profile?fields=#{described_class::BUSINESS_PROFILE_FIELDS}") do |env|
        expect(env.params["fields"]).to eq(described_class::BUSINESS_PROFILE_FIELDS)
        [ 200, graph_json, { data: [ { about: "Hello", vertical: "GROCERY" } ] }.to_json ]
      end
    end

    expect(client.business_profile.dig("data", 0, "about")).to eq("Hello")
    stubs.verify_stubbed_calls
  end

  it "posts profile updates with messaging_product" do
    captured = nil
    allow(client).to receive(:post) { |_path, body| captured = body; { "success" => true } }

    client.update_business_profile(about: "Pickup today")

    expect(captured).to include(about: "Pickup today", messaging_product: "whatsapp")
  end

  it "raises a username change limit error instead of a send rate limit" do
    stub_graph_client do |stub|
      stub.post("/test/222/username") do
        [ 400, graph_json, graph_error("Username changed too many times", 130429, subcode: 2655131) ]
      end
    end

    expect { client.update_username("northwind") }.to raise_error(Meta::Client::UsernameChangeLimitError)
  end

  it "still treats a send 130429 as a rate limit" do
    template = create(:template, user: user, status: "approved")
    payload = Meta::MessagePayload.build(template: template, to: "919830001111", parameters: { "body_1" => "Asha", "body_2" => "NW-1" })
    stub_graph_client do |stub|
      stub.post("/test/222/messages") do
        [ 400, graph_json, graph_error("Rate limit hit", 130429) ]
      end
    end

    expect {
      client.send_template_message(to: "919830001111", template: template, parameters: { "body_1" => "Asha", "body_2" => "NW-1" })
    }.to raise_error(Meta::Client::RateLimitError)
  end

  it "returns persisted demo profile data without calling Meta" do
    demo = create(:user).whatsapp_account
    WhatsappProfile.ensure_for(demo).update!(about: "Demo about")

    expect(described_class.new(demo).business_profile.dig("data", 0, "about")).to eq("Demo about")
  end
end
