module AdsSetup
  def go_live(project, phone_number_id: "222")
    project.whatsapp_account.update!(
      demo_mode: false, waba_id: "111", phone_number_id: phone_number_id, access_token: "whatsapp-token",
      display_phone: "+91 90000 00000", connected_at: Time.current
    )
    stub_whatsapp_number
  end

  def connect_ads(project, demo: false, **attributes)
    return Ads::Connector.new(project: project, user: project.owner).connect_demo if demo

    project.create_ads_connection!({
      demo: false, status: "connected", connected_by: project.owner, access_token: "ads-token", meta_user_id: "900",
      ad_account_id: "555", ad_account_name: "Northwind ads", page_id: "777", page_name: "Northwind Grocery",
      currency: "INR", timezone_name: "Asia/Kolkata", account_status: 1, payment_method: true,
      min_daily_budget: 9000, checked_at: Time.current, terms_accepted_at: Time.current
    }.merge(attributes))
  end

  def ad_attributes(connection, **attributes)
    {
      name: "Festive offer", headline: "Hampers are ready", primary_text: "Order your festive hamper on WhatsApp.",
      greeting: "Hi! How can we help?", prefilled_message: "I would like a hamper.", country: "IN",
      radius_km: 25, daily_budget_input: "500", end_date: Date.current + 7,
      demo: connection.demo?, currency: connection.currency, timezone_name: connection.timezone_name,
      ad_account_id: connection.ad_account_id, page_id: connection.page_id,
      instagram_user_id: connection.instagram_user_id,
      phone_number_id: connection.project.whatsapp_account.phone_number_id
    }.merge(attributes)
  end

  def build_ad(project, **attributes)
    ad = project.ads.new(ad_attributes(project.ads_connection, **attributes))
    ad.image.attach(MediaFiles.attachable(:png)) unless ad.image.attached?
    ad
  end

  # An ad whose Meta objects exist, in whatever state the example needs.
  def create_ad(project, state: "ready", **attributes)
    ad = build_ad(project, **attributes.slice(*Ad.attribute_names.map(&:to_sym), :daily_budget_input))
    ad.save!
    ad.update!({
      state: state, image_hash: "imagehash1", whatsapp_number: "919000000000",
      meta_campaign_id: "c-#{ad.id}", meta_adset_id: "s-#{ad.id}", meta_creative_id: "cr-#{ad.id}", meta_ad_id: "a-#{ad.id}",
      effective_status: (state == "published" ? "ACTIVE" : "PAUSED"),
      published_at: (Time.current if state == "published"), previewed_at: Time.current
    }.merge(attributes.except(:daily_budget_input)))
    ad
  end

  def stub_whatsapp_number
    allow_any_instance_of(Meta::Client).to receive(:get).and_return({ "display_phone_number" => "+91 90000 00000" })
  end
end

# The operator settings that make real ads available.
RSpec.shared_context "ads configured" do
  around do |example|
    keys = { "META_APP_ID" => "123456", "META_APP_SECRET" => "app-secret", "META_ADS_CONFIG_ID" => "654321" }
    previous = keys.keys.index_with { |key| ENV[key] }
    ENV.update(keys)
    example.run
  ensure
    previous.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end
end

RSpec.configure { |config| config.include AdsSetup }
