require "rails_helper"

RSpec.describe Meta::Client, "sending when Meta picks a Messaging account the token cannot use" do
  let(:account) do
    create(:user).whatsapp_account.tap do |record|
      record.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok")
    end
  end

  let(:sent) { [] }

  def refusal(id)
    [ 400, graph_json, graph_error("(#10) Viewer cannot access the provided Paid Message Account #{id}", 10) ]
  end

  def accepted
    [ 200, graph_json, { messages: [ { id: "wamid.sent" } ] }.to_json ]
  end

  def meta_answers(*responses)
    stub_graph_client do |stub|
      stub.post("/test/222/messages") do |env|
        sent << JSON.parse(env.body)
        responses.fetch(sent.size - 1)
      end
    end
  end

  def reply
    described_class.new(account).send_text_message(to: "919830001111", body: "Hello")
  end

  it "leaves the Messaging account to Meta when the send goes through" do
    meta_answers(accepted)

    reply

    expect(sent.size).to eq(1)
    expect(sent.first).not_to have_key("messaging_account_id")
  end

  it "sends once more, naming the connected Messaging account" do
    meta_answers(refusal("999"), accepted)

    expect(reply.dig("messages", 0, "id")).to eq("wamid.sent")
    expect(sent.last).to eq(sent.first.merge("messaging_account_id" => "111"))
  end

  it "does the same for a template send" do
    meta_answers(refusal("999"), accepted)
    template = create(:template, status: "approved")

    described_class.new(account).send_template_message(to: "919830001111", template: template, parameters: { "body_1" => "Asha" })

    expect(sent.last).to include("type" => "template", "messaging_account_id" => "111")
  end

  it "explains both accounts when the connected one is refused too" do
    meta_answers(refusal("999"), refusal("111"))

    expect { reply }.to raise_error(Meta::Client::MessagingAccountError) { |error|
      expect(error.message).to include("Messaging account 999 or the connected one, 111", "WhatsApp page")
      expect(error.display_message).to include("code 10", "trace AbCdEf123")
    }
    expect(sent.size).to eq(2)
  end

  it "does not send again when Meta already picked the connected account" do
    meta_answers(refusal("111"))

    expect { reply }.to raise_error(Meta::Client::MessagingAccountError, /cannot use Messaging account 111\. /)
    expect(sent.size).to eq(1)
  end

  it "reports whatever else Meta says about the second send" do
    meta_answers(refusal("999"), [ 400, graph_json, graph_error("Business eligibility payment issue", 131042) ])

    expect { reply }.to raise_error(Meta::Client::Error, "Business eligibility payment issue")
  end

  it "does not send again for another permission error" do
    meta_answers([ 403, graph_json, graph_error("(#10) Application does not have permission for this action", 10) ])

    expect { reply }.to raise_error(Meta::Client::Error, /Application does not have permission/)
    expect(sent.size).to eq(1)
  end
end
