require "rails_helper"

RSpec.describe Inbox::SessionReply do
  let(:user) { create(:user) }
  let(:account) { user.whatsapp_account }
  let(:project) { user.primary_project }
  let(:bsuid) { "IN.100" }

  def inbound(at: Time.current, from_number: nil, from_bsuid: bsuid, id: "wamid.in")
    InboundMessage.create!(
      whatsapp_account: account, wa_message_id: id, from_number: from_number, from_bsuid: from_bsuid, body: "Hi", received_at: at
    )
  end

  def reply(**address)
    described_class.call(account: account, user: user, body: "Yes, we have it", **address)
  end

  it "replies to a username lead and stores the message" do
    inbound

    message = reply(bsuid: bsuid)

    expect(message).to have_attributes(to_number: nil, to_bsuid: bsuid, kind: "chat", body: "Yes, we have it", user: user, status: "sent")
    expect(message.message_id).to start_with("wamid.demo.")
  end

  it "uses the user id of the latest message when a reply is asked for by number" do
    project.contacts.create!(phone_number: "919830001111", bsuid: bsuid)
    inbound(from_number: "919830001111", at: 2.hours.ago, id: "wamid.old")
    inbound

    expect(reply(to: "919830001111")).to have_attributes(to_number: nil, to_bsuid: bsuid)
  end

  it "refuses once 24 hours have passed since their last message" do
    inbound(at: 25.hours.ago)

    expect { reply(bsuid: bsuid) }.to raise_error(ArgumentError, /last 24 hours/)
    expect(OutboundMessage.count).to eq(0)
  end

  it "refuses when nobody is named" do
    inbound

    expect { reply }.to raise_error(ArgumentError, /last 24 hours/)
  end

  it "refuses a blocked contact" do
    project.contacts.create!(bsuid: bsuid, blocked_at: Time.current)
    inbound

    expect { reply(bsuid: bsuid) }.to raise_error(ArgumentError, /blocked/)
  end

  it "does not pretend to send from a restricted number" do
    account.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok", restricted: true)
    inbound

    expect { reply(bsuid: bsuid) }.to raise_error(ArgumentError, /cannot send right now/)
    expect(OutboundMessage.count).to eq(0)
  end

  it "asks for a reconnect when Meta rejects the token" do
    account.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")
    inbound
    stub_graph_client do |stub|
      stub.post("/test/222/messages") { [ 401, graph_json, graph_error("Token expired", 190) ] }
    end

    expect { reply(bsuid: bsuid) }.to raise_error(Meta::Client::Error)
    expect(account.reload.reconnect_required).to be(true)
    expect(OutboundMessage.count).to eq(0)
  end
end
