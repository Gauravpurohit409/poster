require "rails_helper"

RSpec.describe "Live Chat ad leads", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { create(:user) }
  let(:project) { user.primary_project }

  before { sign_in user }

  def username_contact
    project.contacts.find_by!(phone_number: nil)
  end

  it "receives a sample username lead, shows its ad, and replies to it without calling Meta" do
    expect_any_instance_of(Meta::Client).not_to receive(:connection)

    post inbox_demo_lead_path, params: { kind: "username" }
    lead = username_contact

    get inbox_path
    expect(response.body).to include(lead.display_name, lead.handle, "Phone number not shared")
    expect(response.body).to include("Came from an ad: #{Inbox::DemoLead::HEADLINE}", "demo-ad-120210000000000001")
    expect(response.body).to include(%(name="bsuid" value="#{lead.bsuid}"))

    post inbox_reply_path, params: { bsuid: lead.bsuid, body: "Happy to help" }
    expect(response).to redirect_to(inbox_path(bsuid: lead.bsuid))
    expect(project.outbound_messages.sole).to have_attributes(to_bsuid: lead.bsuid, to_number: nil, body: "Happy to help")

    get inbox_path(bsuid: lead.bsuid)
    expect(response.body).to include("Happy to help")
  end

  it "receives a sample lead that has a number" do
    post inbox_demo_lead_path, params: { kind: "phone" }

    contact = project.contacts.sole
    expect(contact.phone_number).to match(/\A120255501\d\d\z/)
    expect(contact.source).to eq("whatsapp_ad")
    expect(project.consents).to be_empty
  end

  it "keeps one thread when a person is first a username and then a number" do
    account = user.whatsapp_account
    contact = project.contacts.create!(phone_number: "919830001111", bsuid: "IN.100", first_name: "Asha")
    InboundMessage.create!(whatsapp_account: account, wa_message_id: "a", from_bsuid: "IN.100", body: "First", received_at: 2.minutes.ago)
    InboundMessage.create!(whatsapp_account: account, wa_message_id: "b", from_number: "919830001111", body: "Second", received_at: 1.minute.ago)

    get inbox_path(bsuid: contact.bsuid)

    expect(response.body).to include("First", "Second", "2 messages")
    expect(response.body.scan('data-chat-target="thread"').size).to eq(1)
  end

  it "shows no conversation for a number that has none" do
    InboundMessage.create!(whatsapp_account: user.whatsapp_account, wa_message_id: "a", from_number: "919830001111", body: "Hi", received_at: Time.current)

    get inbox_path(number: "919999999999")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Select a conversation")
  end

  it "offers sample leads only in demo mode" do
    user.whatsapp_account.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")

    get inbox_path
    expect(response.body).not_to include("Sample ad lead")

    expect { post inbox_demo_lead_path, params: { kind: "phone" } }.not_to change(InboundMessage, :count)
    expect(flash[:alert]).to match(/demo mode/)
  end
end
