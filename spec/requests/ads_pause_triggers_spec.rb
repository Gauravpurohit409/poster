require "rails_helper"

RSpec.describe "Pausing ads before Poster loses control of them", type: :request do
  include Devise::Test::IntegrationHelpers
  include_context "ads configured"

  let(:user) { create(:user) }
  let(:project) { user.primary_project }
  let!(:api) { fake_marketing_api }
  let(:ad) { create_ad(project, state: "published") }

  before do
    go_live(project)
    connect_ads(project)
    ad
    sign_in user
    allow_any_instance_of(Meta::EmbeddedSignup).to receive(:unsubscribe).and_return(nil)
  end

  around do |example|
    previous = ENV["META_EMBEDDED_SIGNUP_CONFIG_ID"]
    ENV["META_EMBEDDED_SIGNUP_CONFIG_ID"] = "111222"
    example.run
  ensure
    previous.nil? ? ENV.delete("META_EMBEDDED_SIGNUP_CONFIG_ID") : ENV["META_EMBEDDED_SIGNUP_CONFIG_ID"] = previous
  end

  def pauses
    api.requests(:post, ad.meta_campaign_id).select { |call| call.body["status"] == "PAUSED" }
  end

  def refuse_pause
    api.fail_on(:post, ad.meta_campaign_id, message: "Service unavailable", times: 10)
  end

  it "pauses before WhatsApp is disconnected" do
    delete embedded_signup_settings_path

    expect(pauses.size).to eq(1)
    expect(flash[:notice]).to include("WhatsApp disconnected. 1 running ad paused.")
    expect(ad.reload.state).to eq("paused")
  end

  it "still disconnects WhatsApp but says loudly that an ad could not be paused" do
    refuse_pause

    delete embedded_signup_settings_path

    expect(project.whatsapp_account.reload).to be_demo_mode
    expect(flash[:alert]).to include("could NOT pause", "Festive offer")
    expect(flash[:ads_manager_url]).to include("adsmanager")
  end

  it "pauses ads made for a number the workspace moved away from" do
    allow(Meta::EmbeddedSignup).to receive(:connect) do |account:, **|
      account.update!(phone_number_id: "333")
    end

    post embedded_signup_settings_path, params: { code: "good_CODE-1", waba_id: "111", phone_number_id: "333" }

    expect(pauses.size).to eq(1)
  end

  it "leaves ads running when the same number reconnects" do
    allow(Meta::EmbeddedSignup).to receive(:connect).and_return(true)

    post embedded_signup_settings_path, params: { code: "good_CODE-1", waba_id: "111", phone_number_id: "222" }

    expect(pauses).to be_empty
  end

  it "pauses when Meta says the app was removed or the account banned" do
    [
      { "event" => "PARTNER_APP_UNINSTALLED" },
      { "event" => "DISABLED_UPDATE", "ban_info" => { "waba_ban_state" => "DISABLE" } }
    ].each do |value|
      project.whatsapp_account.reload.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "t")
      ad.reload.update!(state: "published", effective_status: "ACTIVE")

      Accounts::ApplyAccountUpdate.call("waba_id" => "111", "value" => value)

      expect(ad.reload.state).to eq("paused")
    end
  end

  it "keeps the project when its ads cannot be paused, until the owner insists" do
    refuse_pause

    delete project_path(project)

    expect(response).to redirect_to(manage_path(ads_still_running: 1))
    expect(flash[:alert]).to include("could NOT pause")
    expect(Project.exists?(project.id)).to be(true)
    follow_redirect!
    expect(response.body).to include("Delete anyway")

    delete project_path(project), params: { delete_anyway: "1" }

    expect(Project.exists?(project.id)).to be(false)
    expect(flash[:alert]).to include("could NOT pause")
  end

  it "pauses before a project is deleted" do
    delete project_path(project)

    expect(pauses.size).to eq(1)
    expect(Project.exists?(project.id)).to be(false)
    expect(Ad.count).to eq(0)
  end

  it "pauses when the login that owns the project is destroyed" do
    user.destroy!

    expect(pauses.size).to eq(1)
    expect(AdsConnection.count).to eq(0)
  end
end
