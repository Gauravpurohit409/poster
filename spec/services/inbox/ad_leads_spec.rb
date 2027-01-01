require "rails_helper"

RSpec.describe "Click-to-WhatsApp leads" do
  let(:user) { create(:user) }
  let(:account) { user.whatsapp_account }
  let(:project) { user.primary_project }
  let(:bsuid) { "IN.13491208655302741918" }
  let(:number) { "919830001111" }

  before { account.update!(phone_number_id: "222", waba_id: "111", demo_mode: true) }

  def referral(**extra)
    {
      "source_url" => "https://fb.me/example", "source_id" => "120210000000000042", "source_type" => "ad",
      "headline" => "Fresh mangoes today", "body" => "Order on WhatsApp", "ctwa_clid" => "clid-1"
    }.merge(extra.stringify_keys)
  end

  # Shaped like Meta's webhook: +from+ and +wa_id+ are left out when Meta has no
  # number to share.
  def deliver(id:, body: "Hi", phone: nil, user_id: bsuid, username: "asha.m", name: "Asha Menon", ad: nil, at: Time.current)
    profile = { "name" => name, "username" => username }.compact
    message = {
      "from" => phone, "from_user_id" => user_id, "id" => id, "timestamp" => at.to_i.to_s,
      "type" => "text", "text" => { "body" => body }, "referral" => ad
    }.compact
    Inbox::ApplyInboundMessages.call(
      "value" => {
        "metadata" => { "phone_number_id" => "222" },
        "contacts" => [ { "profile" => profile, "wa_id" => phone, "user_id" => user_id }.compact ],
        "messages" => [ message ]
      }
    )
  end

  def contact
    project.contacts.sole
  end

  it "stores a lead that has no phone number, with its contact and ad" do
    deliver(id: "wamid.1", ad: referral)

    expect(InboundMessage.sole).to have_attributes(from_number: nil, from_bsuid: bsuid, body: "Hi")
    expect(contact).to have_attributes(
      phone_number: nil, bsuid: bsuid, username: "asha.m", first_name: "Asha", last_name: "Menon", source: "whatsapp_ad"
    )
    expect(contact.source_label).to eq("WhatsApp ad")
    expect(contact.ad_referrals.sole).to have_attributes(
      project_id: project.id, source_id: "120210000000000042", source_type: "ad", headline: "Fresh mangoes today", ctwa_clid: "clid-1"
    )
  end

  it "never opts a lead in to marketing" do
    deliver(id: "wamid.1", phone: number, ad: referral)

    expect(project.consents).to be_empty
    expect(contact).not_to be_opted_in
    expect(Contact::OPT_IN_SOURCES).not_to have_key("whatsapp_ad")
    expect(Consent::SOURCES).not_to include("whatsapp_ad")
  end

  it "treats a redelivered webhook as the same message" do
    2.times { deliver(id: "wamid.1", ad: referral) }

    expect(InboundMessage.count).to eq(1)
    expect(project.contacts.count).to eq(1)
    expect(AdReferral.count).to eq(1)
  end

  it "keeps one contact per username lead and records each ad they came from" do
    deliver(id: "wamid.1", ad: referral)
    deliver(id: "wamid.2", body: "Still there?")
    deliver(id: "wamid.3", ad: referral(source_id: "999", source_type: "post", ctwa_clid: nil))

    expect(project.contacts.count).to eq(1)
    expect(contact.ad_referrals.pluck(:source_id)).to contain_exactly("120210000000000042", "999")
    expect(contact.ad_referrals.find_by(source_id: "999")).to have_attributes(source_type: "post", ctwa_clid: nil)
  end

  it "fills the name only when it is blank" do
    project.contacts.create!(phone_number: number, name: "Mrs Menon", source: "manual_entry")

    deliver(id: "wamid.1", phone: number, name: "Asha 🌸", ad: referral)

    expect(contact).to have_attributes(name: "Mrs Menon", source: "manual_entry", bsuid: bsuid)
  end

  it "cuts a long profile name down to what a contact can hold" do
    deliver(id: "wamid.1", name: "#{"a" * 60} #{"b" * 60}")

    expect(contact.first_name.length).to eq(40)
    expect(contact.name.length).to be <= 80
  end

  it "marks a contact that did not come from an ad as an inbound reply" do
    deliver(id: "wamid.1", ad: referral(source_id: nil))

    expect(contact.source).to eq("inbound_message")
    expect(AdReferral.count).to eq(0)
  end

  it "adds the number to the same contact when Meta later sends it" do
    deliver(id: "wamid.1", ad: referral)
    deliver(id: "wamid.2", phone: number)

    expect(contact).to have_attributes(phone_number: number, bsuid: bsuid)
  end

  it "merges the username contact into the one already listed under the number" do
    deliver(id: "wamid.1", ad: referral)
    existing = project.contacts.create!(phone_number: number, source: "manual_entry")
    project.contacts.find_by(bsuid: bsuid).apply_tag_names!("weekend")

    deliver(id: "wamid.2", phone: number)

    expect(contact).to have_attributes(id: existing.id, bsuid: bsuid, first_name: "Asha")
    expect(contact.ad_referrals.count).to eq(1)
    expect(contact.tags.pluck(:name)).to eq([ "weekend" ])
  end

  it "saves the message, contact, and referral together or not at all" do
    allow_any_instance_of(AdReferral).to receive(:valid?).and_raise(ActiveRecord::StatementInvalid, "boom")

    expect { deliver(id: "wamid.1", ad: referral) }.to raise_error(ActiveRecord::StatementInvalid)
    expect(InboundMessage.count).to eq(0)
    expect(project.contacts.count).to eq(0)

    allow_any_instance_of(AdReferral).to receive(:valid?).and_call_original
    deliver(id: "wamid.1", ad: referral)

    expect([ InboundMessage.count, project.contacts.count, AdReferral.count ]).to eq([ 1, 1, 1 ])
  end

  it "ignores a message that names nobody" do
    expect { deliver(id: "wamid.1", user_id: nil) }.not_to change(InboundMessage, :count)
  end

  describe "STOP and START" do
    before { OptSetting.ensure_for!(project).update!(opt_out_reply_enabled: true, opt_out_reply: "Done. {$number}") }

    it "opts out a username lead and confirms to their user id" do
      deliver(id: "wamid.1", body: "STOP")

      expect(project.consents.sole).to have_attributes(phone_number: nil, bsuid: bsuid)
      expect(contact).to be_opted_out
      expect(project.outbound_messages.sole).to have_attributes(to_number: nil, to_bsuid: bsuid, kind: "opt_out_confirmation")

      deliver(id: "wamid.2", body: "START")

      expect(project.contacts.sole).not_to be_opted_out
    end

    it "still excludes the person once their number is known" do
      deliver(id: "wamid.1", body: "STOP")
      deliver(id: "wamid.2", phone: number, body: "Hello")

      expect(Contacts::Sendable.excluded?(project: project, phone_number: number)).to be(true)
      expect(project.consents.sole).to have_attributes(phone_number: number, bsuid: bsuid)
    end

    it "still excludes them when the number is typed onto the username contact by hand" do
      deliver(id: "wamid.1", body: "STOP")
      contact.update!(phone_number: number)

      expect(Contacts::Sendable.excluded?(project: project, phone_number: number)).to be(true)
    end

    it "carries an opt-out from the number to the user id" do
      Consent.revoke!(project: project, phone_number: number, reason: "stop")

      deliver(id: "wamid.1", phone: number)
      deliver(id: "wamid.2", body: "Hello")

      expect(project.contacts.sole).to be_opted_out
    end

    it "keeps the stricter record when both had one" do
      Consent.record!(project: project, phone_number: number, source: "website_form", wording: "Joined")
      deliver(id: "wamid.1", body: "STOP")

      deliver(id: "wamid.2", phone: number, body: "Hello")

      expect(project.consents.sole).to have_attributes(phone_number: number, bsuid: bsuid)
      expect(project.consents.sole).not_to be_active
    end
  end

  describe "a changed user id" do
    def change_id(id:, from_id:, to_id:, new_phone: nil, old_phone: nil)
      Inbox::ApplyInboundMessages.call(
        "value" => {
          "metadata" => { "phone_number_id" => "222" },
          "messages" => [ {
            "id" => id, "from" => old_phone, "timestamp" => Time.current.to_i.to_s, "type" => "system",
            "system" => { "type" => "user_changed_user_id", "previous_user_id" => from_id, "user_id" => to_id, "wa_id" => new_phone }.compact
          }.compact ]
        }
      )
    end

    it "moves the contact, thread, and opt-out without opening the reply window" do
      deliver(id: "wamid.1", body: "STOP", at: 2.days.ago)

      change_id(id: "wamid.sys", from_id: bsuid, to_id: "IN.999", new_phone: number)

      expect(contact).to have_attributes(bsuid: "IN.999", phone_number: number)
      expect(contact).to be_opted_out
      expect(InboundMessage.sole.from_bsuid).to eq("IN.999")
      expect(Inbox::SessionReply.open_message(account, bsuid: "IN.999")).to be_nil
    end

    it "finds the contact by the old number when Meta leaves out the old id" do
      deliver(id: "wamid.1", phone: number)

      change_id(id: "wamid.sys", from_id: nil, to_id: "IN.999", old_phone: number)

      expect(contact.bsuid).to eq("IN.999")
      expect(InboundMessage.sole.from_bsuid).to eq("IN.999")
    end
  end
end
