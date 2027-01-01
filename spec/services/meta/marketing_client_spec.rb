require "rails_helper"

RSpec.describe Meta::MarketingClient do
  let!(:api) { fake_marketing_api }
  let(:client) { described_class.new("ads-token") }

  it "raises the Meta client errors, with Marketing API throttle codes as rate limits" do
    [ 17, 613, 80004 ].each do |code|
      api.fail_on(:get, "act_555", code: code, message: "User request limit reached")
      expect { client.account_info("555") }.to raise_error(Meta::Client::RateLimitError, /limit/)
    end

    api.fail_on(:get, "act_555", code: 190, message: "Session has expired")
    expect { client.account_info("555") }.to raise_error(Meta::Client::Error) { |error| expect(error).to be_token_problem }
  end

  it "turns a network failure into a Meta error" do
    allow(client).to receive(:connection).and_raise(Faraday::ConnectionFailed.new("down"))

    expect { client.set_status("1", "PAUSED") }.to raise_error(Meta::Client::Error, /Could not reach Meta/)
  end

  it "reads the ad account's readiness" do
    api.respond(:get, "act_555", { name: "Shop", account_status: 3, currency: "AED", timezone_name: "Asia/Dubai", min_daily_budget: "400" })

    expect(client.account_info("555")).to include(account_status: 3, currency: "AED", payment_method: false, min_daily_budget: 400)
  end

  it "uploads the image as bytes and returns its hash" do
    expect(client.upload_image("555", "png-bytes")).to eq("imagehash1")

    call = api.requests(:post, "act_555/adimages").first
    expect(Base64.decode64(call.body["bytes"])).to eq("png-bytes")
  end

  it "only uses a preview frame served by Facebook" do
    expect(client.preview_src("cr1", "MOBILE_FEED_STANDARD")).to eq("https://www.facebook.com/ads/api/preview_iframe.php?d=abc&t=1")

    [ %(<iframe src="https://evil.example/x"></iframe>), %(<iframe src="javascript:alert(1)"></iframe>), %(<script>alert(1)</script>), "" ].each do |body|
      api.respond(:get, "cr1/previews", { data: [ { body: body } ] })
      expect(client.preview_src("cr1", "MOBILE_FEED_STANDARD")).to be_nil
    end
  end

  it "reads conversations and spend from insights" do
    api.respond(:get, "act_555/insights", { data: [ {
      campaign_id: "c1", impressions: "1200", reach: "900", clicks: "30", spend: "451.25",
      actions: [ { action_type: "link_click", value: "30" }, { action_type: "onsite_conversion.messaging_conversation_started_7d", value: "11" } ]
    } ] })

    expect(client.campaign_insights("555", [ "c1" ])).to eq(
      "c1" => { impressions: 1200, reach: 900, clicks: 30, spend: BigDecimal("451.25"), conversations: 11 }
    )
    expect(api.calls.last.params).to include("level" => "campaign", "date_preset" => "maximum")
  end

  it "reads review rejections and delivery issues" do
    api.respond(:get, "", { "a1" => {
      effective_status: "DISAPPROVED",
      ad_review_feedback: { global: { "Personal attributes" => "Ads cannot imply a personal trait." } },
      issues_info: [ { error_summary: "Payment method declined" } ]
    } })

    expect(client.ad_statuses([ "a1" ])).to eq("a1" => {
      effective_status: "DISAPPROVED",
      feedback: [ "Personal attributes: Ads cannot imply a personal trait.", "Payment method declined" ]
    })
  end

  it "reads statuses in batches Graph accepts" do
    client.ad_statuses((1..120).map { |number| "a#{number}" })

    expect(api.calls.map { |call| call.params["ids"].split(",").size }).to eq([ 50, 50, 20 ])
  end
end
