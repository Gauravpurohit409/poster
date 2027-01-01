require "rails_helper"

RSpec.describe "Meta's deauthorize and data deletion callbacks for ads", type: :request do
  include_context "ads configured"

  let(:project) { create(:user).primary_project }
  let!(:api) { fake_marketing_api }

  before do
    go_live(project)
    connect_ads(project)
  end

  def signed_request(user_id, secret: "app-secret")
    payload = Base64.urlsafe_encode64({ user_id: user_id, algorithm: "HMAC-SHA256" }.to_json, padding: false)
    "#{Base64.urlsafe_encode64(OpenSSL::HMAC.digest("SHA256", secret, payload), padding: false)}.#{payload}"
  end

  around do |example|
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  it "pauses ads and drops the token on deauthorize" do
    ad = create_ad(project, state: "published")

    post webhooks_deauthorize_path, params: { signed_request: signed_request("900") }

    expect(response).to have_http_status(:ok)
    expect(api.requests(:post, ad.meta_campaign_id).size).to eq(1)
    expect(project.ads_connection.reload).to have_attributes(status: "reconnect_required", access_token: nil)
    expect(ad.reload.state).to eq("paused")
  end

  it "records on the ad when Meta no longer lets it be paused" do
    ad = create_ad(project, state: "published")
    api.fail_on(:post, ad.meta_campaign_id, message: "Application was removed", code: 190)

    post webhooks_deauthorize_path, params: { signed_request: signed_request("900") }

    expect(ad.reload).to have_attributes(state: "published", pause_error: start_with("Application was removed"))
    expect(project.ads_connection.reload.access_token).to be_nil
  end

  it "rejects a forged request" do
    post webhooks_deauthorize_path, params: { signed_request: signed_request("900", secret: "guess") }

    expect(response).to have_http_status(:bad_request)
    expect(project.ads_connection.reload.access_token).to eq("ads-token")
  end

  it "ignores other people's ids" do
    post webhooks_deauthorize_path, params: { signed_request: signed_request("901") }
    post webhooks_data_deletion_path, params: { signed_request: signed_request("901") }

    expect(project.ads_connection.reload.access_token).to eq("ads-token")
  end

  it "deletes the token, Meta ids and results on a data deletion request" do
    ad = create_ad(project, state: "published", impressions: 50, spend: 10)

    post webhooks_data_deletion_path, params: { signed_request: signed_request("900") }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include("confirmation_code", "url")
    expect(AdsConnection.count).to eq(0)
    expect(ad.reload).to have_attributes(
      state: "paused", name: "Festive offer", meta_campaign_id: nil, meta_ad_id: nil, ad_account_id: nil,
      page_id: nil, image_hash: nil, impressions: 0, spend: 0
    )

    get response.parsed_body["url"]
    expect(response.body).to include("deleted that ads connection")
  end

  it "keeps another member's connection when only a pending signup is theirs" do
    project.ads_connection.update!(pending_access_token: "half", pending: { "meta_user_id" => "901" })

    post webhooks_data_deletion_path, params: { signed_request: signed_request("901") }

    expect(project.ads_connection.reload).to have_attributes(access_token: "ads-token", pending: {})
  end

  it "also removes a signup that had not finished" do
    project.ads_connection.update!(
      status: "pending_assets", meta_user_id: nil, access_token: nil, ad_account_id: nil, page_id: nil,
      pending_access_token: "half", pending: { "meta_user_id" => "900" }
    )

    post webhooks_deauthorize_path, params: { signed_request: signed_request("900") }

    expect(AdsConnection.count).to eq(0)
  end
end
