require "rails_helper"

RSpec.describe "Ads", type: :request do
  include Devise::Test::IntegrationHelpers
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user) }
  let(:project) { user.primary_project }

  before { sign_in user }

  def form_params(**overrides)
    {
      ad: {
        name: "Festive offer", headline: "Hampers are ready", primary_text: "Order on WhatsApp.",
        greeting: "Hi!", prefilled_message: "I would like a hamper.", special_ad_category: "NONE",
        country: "IN", city_name: "", city_key: "", radius_km: "25", age_min: "18", age_max: "65", gender: "all",
        daily_budget_input: "500", end_date: (Date.current + 5).iso8601, image: MediaFiles.upload(:png)
      }.merge(overrides)
    }
  end

  context "in demo mode" do
    let!(:api) { fake_marketing_api }

    before { connect_ads(project, demo: true) }

    it "creates, previews, publishes, reports and pauses an ad without calling Meta" do
      get new_ad_path
      expect(response.body).to include("Daily budget (INR)", "At least INR 90.00")

      perform_enqueued_jobs(only: CreateAdJob) { post ads_path, params: form_params }
      ad = project.ads.sole
      expect(response).to redirect_to(ad_path(ad))
      expect(ad.reload.state).to eq("ready")
      expect(ad.image).to be_attached
      expect(ad.image.download).to eq(MediaFiles::CONTENT[:png])

      get ad_path(ad)
      expect(response.body).to include("demo preview", "Publish and start spending?", "INR 500.00", "Meta can spend more than the daily budget")
      expect(ad.reload.previewed_at).to be_present

      post publish_ad_path(ad), params: { confirm_spend: "1" }
      expect(ad.reload.state).to eq("published")
      perform_enqueued_jobs(only: SimulateAdReviewJob)
      expect(ad.reload.effective_status).to eq("ACTIVE")

      travel 5.minutes do
        post refresh_ad_path(ad)
        get ad_path(ad)
        expect(response.body).to include("Conversations started", "Cost per conversation", "Poster fee: none", "OUTCOME_ENGAGEMENT")
        expect(ad.reload.conversations).to be_positive
        expect(ad.spend).to be_positive
      end

      post pause_ad_path(ad)
      expect(ad.reload.state).to eq("paused")

      get ads_path
      expect(response.body).to include("Festive offer", "Paused")
      expect(api.calls).to be_empty
    end

    it "still shows an ad after its demo connection is gone, and hides Ads once the workspace goes live" do
      perform_enqueued_jobs(only: CreateAdJob) { post ads_path, params: form_params }
      ad = project.ads.sole
      get ad_path(ad)
      delete ads_connection_path

      get ad_path(ad)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Reconnect this ad")

      go_live(project)
      get ads_path
      expect(response).to redirect_to(dashboard_path)
    end

    it "rejects scam wording in review" do
      perform_enqueued_jobs(only: CreateAdJob) { post ads_path, params: form_params(headline: "You have won a hamper") }
      ad = project.ads.sole
      get ad_path(ad)
      post publish_ad_path(ad), params: { confirm_spend: "1" }
      perform_enqueued_jobs(only: SimulateAdReviewJob)

      get ad_path(ad)
      expect(response.body).to include("Rejected", "What Meta says")
    end

    it "will not publish without the spend confirmation" do
      ad = create_ad(project)

      post publish_ad_path(ad)

      expect(flash[:alert]).to include("Confirm the budget")
      expect(ad.reload.state).to eq("ready")
    end

    it "shows form errors and keeps nothing" do
      post ads_path, params: form_params(daily_budget_input: "5", end_date: "")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("this ad account&#39;s minimum", "End date is required")
      expect(Ad.count).to eq(0)
    end

    it "searches cities" do
      get cities_ads_path, params: { country: "IN", q: "kol" }

      expect(response.parsed_body).to eq([ { "key" => "demo-kolkata-west-bengal", "name" => "Kolkata, West Bengal" } ])
    end

    it "keeps each project's ads to itself" do
      other = create(:user).primary_project
      connect_ads(other, demo: true)
      theirs = create_ad(other, state: "published")

      get ads_path
      expect(response.body).not_to include(ad_path(theirs))
      post pause_ad_path(theirs)
      expect(response).to have_http_status(:not_found)
      expect(theirs.reload.state).to eq("published")
    end
  end

  context "with a real ad account" do
    include_context "ads configured"

    let!(:api) { fake_marketing_api }

    before do
      go_live(project)
      connect_ads(project, instagram_user_id: "888", instagram_username: "northwind")
    end

    it "shows Meta's preview before offering to publish" do
      ad = create_ad(project, previewed_at: nil)

      get ad_path(ad)

      expect(response.body).to include("Facebook feed preview from Meta", "Instagram feed preview from Meta")
      expect(response.body).to include(%(src="https://www.facebook.com/ads/api/preview_iframe.php?d=abc&amp;t=1"))
      expect(response.body).to include("Publish and start spending?")
      expect(response.headers["Content-Security-Policy"]).to include("https://business.facebook.com")
      expect(ad.reload.previewed_at).to be_present
    end

    it "does not offer Publish when Meta returns no preview" do
      api.fail_on(:get, /previews/, message: "Creative is not ready", times: 5)
      ad = create_ad(project, previewed_at: nil)

      get ad_path(ad)

      expect(response.body).to include("Creative is not ready")
      expect(response.body).not_to include("Publish and start spending?")
      expect(ad.reload.previewed_at).to be_nil
    end

    it "warns with a link to Ads Manager when a pause fails" do
      ad = create_ad(project, state: "published")
      api.fail_on(:post, ad.meta_campaign_id, message: "Service unavailable")

      post pause_ad_path(ad)

      expect(flash[:alert]).to include("could NOT pause", "still be spending")
      follow_redirect!
      expect(response.body).to include("Open Ads Manager", "selected_campaign_ids=#{ad.meta_campaign_id}")
    end

    it "shows the throttle instead of calling again" do
      ad = create_ad(project, state: "published")
      api.fail_on(:get, "", code: 613, message: "Calls to this api have exceeded the rate limit")

      post refresh_ad_path(ad)
      expect(flash[:alert]).to include("rate limiting")

      expect { post refresh_ad_path(ad) }.not_to change { api.calls.size }
    end

    it "reports a city search Meta cannot answer" do
      api.fail_on(:get, "search", message: "Invalid token", code: 190)

      get cities_ads_path, params: { country: "IN", q: "kol" }

      expect(response).to have_http_status(:bad_gateway)
      expect(project.ads_connection.reload.status).to eq("reconnect_required")
    end
  end
end
