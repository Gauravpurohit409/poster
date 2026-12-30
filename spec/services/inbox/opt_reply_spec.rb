require "rails_helper"

RSpec.describe "Opt replies" do
  let(:user) { create(:user) }
  let(:account) { user.whatsapp_account }
  let(:project) { user.primary_project }

  before do
    account.update!(phone_number_id: "222", waba_id: "111", demo_mode: true)
  end

  def payload(body)
    {
      "value" => {
        "metadata" => { "phone_number_id" => "222" },
        "messages" => [ { "id" => "wamid.#{body}", "from" => "919830001111", "timestamp" => Time.current.to_i.to_s, "type" => "text", "text" => { "body" => body } } ]
      }
    }
  end

  it "revokes consent for a custom keyword and sends the confirmation when enabled" do
    setting = OptSetting.ensure_for!(project)
    setting.update!(opt_out_keywords: setting.opt_out_keywords + [ "leave me" ], opt_out_reply_enabled: true)

    Inbox::ApplyInboundMessages.call(payload("leave me"))

    expect(Consent.find_by(project: project, phone_number: "919830001111").revoked_at).to be_present
    expect(project.outbound_messages.where(kind: "opt_out_confirmation").count).to eq(1)
    expect(Contacts::Sendable.excluded?(project: project, phone_number: "919830001111")).to be(true)
  end

  it "does not treat a sentence that merely contains stop as an opt out" do
    Inbox::ApplyInboundMessages.call(payload("please do not stop"))

    expect(Consent.find_by(project: project, phone_number: "919830001111")).to be_nil
  end
end
