require "rails_helper"

RSpec.describe Meta::Client, "text messages" do
  let(:account) do
    create(:user).whatsapp_account.tap do |record|
      record.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")
    end
  end

  def sent_body(**address)
    sent = nil
    stub_graph_client do |stub|
      stub.post("/test/222/messages") do |env|
        sent = JSON.parse(env.body)
        [ 200, graph_json, { messages: [ { id: "wamid.sent" } ] }.to_json ]
      end
    end
    described_class.new(account).send_text_message(body: "Hello", **address)
    sent
  end

  it "addresses a phone number with +, so Meta does not add the business's country code" do
    body = sent_body(to: "919830001111", recipient: "IN.100")

    expect(body).to include("messaging_product" => "whatsapp", "to" => "+919830001111", "type" => "text")
    expect(body).not_to have_key("recipient")
    expect(body.dig("text", "body")).to eq("Hello")
  end

  it "addresses a person with no number by their user id in recipient" do
    body = sent_body(recipient: "IN.100")

    expect(body).to include("recipient" => "IN.100", "recipient_type" => "individual")
    expect(body).not_to have_key("to")
  end
end
