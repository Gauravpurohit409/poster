require "rails_helper"

RSpec.describe Ads::Creator do
  include_context "ads configured"

  let(:user) { create(:user) }
  let(:project) { user.primary_project }
  let!(:api) { fake_marketing_api }

  before do
    go_live(project)
    connect_ads(project)
  end

  def submit(ad)
    described_class.new(ad).submit("png-bytes")
  end

  def run(ad)
    perform_enqueued_jobs(only: CreateAdJob)
    ad.reload
  end

  it "leaves the ads connection alone when the WhatsApp token has expired" do
    ad = build_ad(project)
    submit(ad)
    allow_any_instance_of(Meta::Client).to receive(:get)
      .and_raise(Meta::Client::Error.new("Session has expired", code: 190))

    run(ad)

    expect(ad).to have_attributes(state: "create_failed", last_error: a_string_including("Reconnect WhatsApp"))
    expect(project.ads_connection.reload.status).to eq("connected")
  end

  it "uploads the image in the request, then creates every object paused" do
    ad = build_ad(project, city_key: "2295420", city_name: "Kolkata", age_min: 22, age_max: 45, gender: "women")

    expect(submit(ad)).to be(true)
    expect(ad.image_hash).to eq("imagehash1")
    expect(api.writes.map(&:path)).to eq([ "act_555/adimages" ])

    run(ad)

    expect(ad.state).to eq("ready")
    expect(ad.attributes.values_at("meta_campaign_id", "meta_adset_id", "meta_creative_id", "meta_ad_id")).to all(be_present)

    campaign = api.requests(:post, "act_555/campaigns").first.body
    expect(campaign).to include(
      "objective" => "OUTCOME_ENGAGEMENT", "status" => "PAUSED", "special_ad_categories" => [],
      "is_adset_budget_sharing_enabled" => false
    )

    ad_set = api.requests(:post, "act_555/adsets").first.body
    expect(ad_set).to include(
      "destination_type" => "WHATSAPP", "optimization_goal" => "CONVERSATIONS", "billing_event" => "IMPRESSIONS",
      "daily_budget" => 50_000, "status" => "PAUSED",
      "promoted_object" => { "page_id" => "777", "whatsapp_phone_number" => "919000000000" }
    )
    expect(ad_set["end_time"]).to eq("#{Date.current + 7}T23:59:00+05:30")
    expect(ad_set["targeting"]).to eq(
      "geo_locations" => { "cities" => [ { "key" => "2295420", "radius" => 25, "distance_unit" => "kilometer" } ] },
      "age_min" => 22, "age_max" => 45, "genders" => [ 2 ], "targeting_automation" => { "advantage_audience" => 0 }
    )
    expect(ad_set).not_to include("dsa_payor", "dsa_beneficiary")

    story = api.requests(:post, "act_555/adcreatives").first.body["object_story_spec"]
    expect(story["page_id"]).to eq("777")
    expect(story["link_data"]).to include(
      "image_hash" => "imagehash1",
      "call_to_action" => { "type" => "WHATSAPP_MESSAGE", "value" => { "app_destination" => "WHATSAPP" } }
    )
    welcome = JSON.parse(story["link_data"]["page_welcome_message"])
    expect(welcome.dig("text_format", "message")).to eq(
      "autofill_message" => { "content" => "I would like a hamper." }, "text" => "Hi! How can we help?"
    )

    expect(api.requests(:post, "act_555/ads").first.body).to include("status" => "PAUSED")
    expect(api.writes.none? { |call| call.body["status"] == "ACTIVE" }).to be(true)
  end

  it "sends the declared category with its country, and the EU payer and beneficiary" do
    ad = build_ad(project, country: "DE", special_ad_category: "EMPLOYMENT", dsa_payor: "Northwind", dsa_beneficiary: "Northwind")
    submit(ad)
    run(ad)

    expect(api.requests(:post, "act_555/campaigns").first.body).to include(
      "special_ad_categories" => [ "EMPLOYMENT" ], "special_ad_category_country" => [ "DE" ]
    )
    expect(api.requests(:post, "act_555/adsets").first.body).to include("dsa_payor" => "Northwind", "dsa_beneficiary" => "Northwind")
  end

  it "keeps what was created and resumes without making a second campaign" do
    api.fail_on(:post, "act_555/adsets", message: "Page is not linked to this WhatsApp number", code: 100, subcode: 1487246)
    ad = build_ad(project)
    submit(ad)
    run(ad)

    expect(ad.state).to eq("create_failed")
    expect(ad.last_error).to include("Page is not linked")
    campaign_id = ad.meta_campaign_id
    expect(campaign_id).to be_present

    described_class.new(ad).resume
    run(ad)

    expect(ad.state).to eq("ready")
    expect(ad.meta_campaign_id).to eq(campaign_id)
    expect(api.requests(:post, "act_555/campaigns").size).to eq(1)
  end

  it "looks for an object by name before creating it again after a lost response" do
    ad = build_ad(project)
    submit(ad)
    ad.update!(state: "create_failed", create_step: "campaign")
    api.respond(:get, "act_555/campaigns", ->(_call) { { data: [ { id: "31337", name: ad.meta_name } ] } })

    described_class.new(ad).resume
    perform_enqueued_jobs(only: CreateAdJob)

    expect(ad.reload.meta_campaign_id).to eq("31337")
    expect(api.requests(:post, "act_555/campaigns")).to be_empty
  end

  it "ignores a job from an earlier attempt" do
    ad = build_ad(project)
    submit(ad)
    ad.update!(create_attempt: 2)

    described_class.new(ad).run(1)

    expect(ad.reload.state).to eq("creating")
    expect(api.requests(:post, "act_555/campaigns")).to be_empty
  end

  it "fails without retrying when the job hits something unexpected" do
    allow(Ads::Payloads).to receive(:campaign).and_raise(Faraday::TimeoutError)
    ad = build_ad(project)
    submit(ad)

    expect { run(ad) }.not_to raise_error
    expect(ad.state).to eq("create_failed")
    expect(enqueued_jobs.map { |job| job["job_class"] }).not_to include("CreateAdJob")
  end

  it "saves nothing when Meta refuses the image" do
    api.fail_on(:post, "act_555/adimages", message: "Image too small")

    ad = build_ad(project)
    expect(submit(ad)).to be(false)
    expect(ad.errors.full_messages.join).to include("Image too small")
    expect(Ad.count).to eq(0)
  end

  it "does not create while the account cannot deliver" do
    project.ads_connection.update!(payment_method: false)

    ad = build_ad(project)
    expect(submit(ad)).to be(false)
    expect(ad.errors.full_messages.join).to include("Add a payment method")
    expect(api.writes).to be_empty
  end

  it "deletes the paused campaign when an unpublished ad is discarded" do
    ad = create_ad(project)
    campaign_id = ad.meta_campaign_id

    described_class.new(ad).discard

    expect(api.requests(:delete, campaign_id).size).to eq(1)
    expect(Ad.count).to eq(0)
  end

  it "keeps published ads" do
    ad = create_ad(project, state: "published")

    expect { described_class.new(ad).discard }.to raise_error(Ads::Creator::Failure)
    expect(ad.reload).to be_persisted
  end
end
