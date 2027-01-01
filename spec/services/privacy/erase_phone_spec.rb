require "rails_helper"

RSpec.describe Privacy::ErasePhone do
  let(:user) { create(:user) }
  let(:number) { "919830001111" }

  def opted_out_number
    template = create(:template, user: user, status: "approved")
    campaign = user.campaigns.create!(
      template: template,
      name: "List",
      status: "completed",
      default_parameters: { "body_1" => "A", "body_2" => "B" }
    )
    campaign.recipients.create!(phone_number: number)
    user.contacts.create!(phone_number: number, name: "Asha Menon")
    Consent.revoke!(user: user, phone_number: number, reason: "stop")
    InboundMessage.create!(
      whatsapp_account: user.whatsapp_account,
      wa_message_id: "wamid.erase",
      from_number: number,
      body: "STOP",
      received_at: Time.current
    )
  end

  it "keeps a hash of an opted-out number and drops the number itself" do
    opted_out_number

    described_class.call(user: user, phone_number: "+91 98300 01111")

    suppression = MarketingSuppression.find_by!(user: user)
    expect(suppression.phone_digest).to eq(Digest::SHA256.hexdigest(number))
    expect(suppression.phone_digest).not_to include(number)
    expect(Consent.where(user: user)).to be_empty
    expect(Contact.where(user: user)).to be_empty
    expect(CampaignRecipient.joins(:campaign).where(campaigns: { user_id: user.id })).to be_empty
    expect(InboundMessage.where(whatsapp_account: user.whatsapp_account)).to be_empty
    expect(MarketingSuppression.suppressed?(user: user, phone_number: number)).to be(true)
  end

  it "does not keep a hash when the number had not opted out" do
    Consent.record!(user: user, phone_number: number, source: "manual_entry", wording: "Asked to be listed")

    described_class.call(user: user, phone_number: number)

    expect(MarketingSuppression.where(user: user)).to be_empty
    expect(Consent.where(user: user)).to be_empty
  end

  it "leaves the hash in place when the person later replies START" do
    opted_out_number
    described_class.call(user: user, phone_number: number)

    Consent.restore!(user: user, phone_number: number)

    expect(MarketingSuppression.suppressed?(user: user, phone_number: number)).to be(true)
  end

  def username_lead(bsuid: "IN.100", phone_number: nil)
    project = user.primary_project
    contact = project.contacts.create!(bsuid: bsuid, phone_number: phone_number, source: "whatsapp_ad")
    contact.ad_referrals.create!(project: project, source_id: "1", source_type: "ad", received_at: Time.current)
    InboundMessage.create!(whatsapp_account: user.whatsapp_account, wa_message_id: "wamid.#{bsuid}", from_bsuid: bsuid, body: "Hi", received_at: Time.current)
    OutboundMessage.create!(project: project, whatsapp_account: user.whatsapp_account, to_bsuid: bsuid, body: "Hello", sent_at: Time.current)
    contact
  end

  it "erases a username lead and their ad, keeping a hash of the user id if they had opted out" do
    username_lead
    other = username_lead(bsuid: "IN.200")
    Consent.revoke!(user: user, bsuid: "IN.100", reason: "stop")

    described_class.call(user: user, bsuid: "IN.100")

    expect(Contact.where(user: user)).to contain_exactly(other)
    expect(AdReferral.pluck(:contact_id)).to eq([ other.id ])
    expect(InboundMessage.pluck(:from_bsuid)).to eq([ "IN.200" ])
    expect(OutboundMessage.pluck(:to_bsuid)).to eq([ "IN.200" ])
    expect(Consent.where(user: user)).to be_empty
    expect(MarketingSuppression.where(user: user).pluck(:phone_digest)).to eq([ Digest::SHA256.hexdigest("IN.100") ])
    expect(MarketingSuppression.suppressed?(user: user, bsuid: "IN.100")).to be(true)
  end

  it "erases what is stored under the user id when asked by number" do
    username_lead(phone_number: number)

    described_class.call(user: user, phone_number: number)

    expect([ Contact.count, AdReferral.count, InboundMessage.count, OutboundMessage.count ]).to eq([ 0, 0, 0, 0 ])
  end

  it "refuses to run without a number or user id, which would match every lead" do
    username_lead

    expect { described_class.call(user: user, phone_number: "") }.to raise_error(ArgumentError)
    expect(Contact.count).to eq(1)
  end

  it "removes ad referrals when the account is deleted" do
    username_lead

    user.destroy!

    expect([ AdReferral.count, Contact.count, InboundMessage.count ]).to eq([ 0, 0, 0 ])
  end

  it "drops the hash when the desk account is deleted" do
    opted_out_number
    described_class.call(user: user, phone_number: number)

    user.destroy!

    expect(MarketingSuppression.count).to eq(0)
  end
end
