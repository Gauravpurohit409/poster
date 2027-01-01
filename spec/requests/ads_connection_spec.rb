require "rails_helper"

RSpec.describe "Ads connection", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:user) { create(:user) }
  let(:project) { user.primary_project }

  before { sign_in user }

  def connect(**params)
    post ads_connection_path, params: { accept_terms: "1", code: "good_CODE-1", **params }
  end

  context "in a demo workspace" do
    let!(:api) { fake_marketing_api }

    it "shows Ads and connects a demo ad account without calling Meta" do
      get dashboard_path
      expect(response.body).to include(%(href="#{ads_path}"))

      get ads_connection_path
      expect(response.body).to include("Connect a demo ad account")
      expect(response.body).not_to include("Connect with Meta")
      expect(response.body).to include(Ads::Links::ADVERTISING_STANDARDS)

      post ads_connection_path, params: { demo: "1", accept_terms: "1" }

      expect(response).to redirect_to(ads_path)
      expect(project.reload.ads_connection).to have_attributes(demo: true, currency: "INR", terms_accepted_by: user)
      expect(api.calls).to be_empty
    end

    it "requires Meta's terms" do
      post ads_connection_path, params: { demo: "1" }

      expect(flash[:alert]).to include("Accept Meta's advertising terms")
      expect(project.reload.ads_connection).to be_nil
    end

    it "will not connect a real ad account" do
      connect

      expect(flash[:alert]).to include("live WhatsApp number").or include("not available")
      expect(api.calls).to be_empty
    end
  end

  context "in a live workspace before ads are configured" do
    before { go_live(project) }

    it "hides Ads entirely" do
      get dashboard_path
      expect(response.body).not_to include(%(href="#{ads_path}"))

      get ads_path
      expect(response).to redirect_to(dashboard_path)

      connect
      expect(response).to redirect_to(dashboard_path)
      expect(project.reload.ads_connection).to be_nil
    end
  end

  context "in a live workspace" do
    include_context "ads configured"

    let!(:api) { fake_marketing_api }

    before { go_live(project) }

    it "offers Meta's signup with the ads configuration" do
      get ads_connection_path

      expect(response.body).to include("Connect with Meta", %(data-ads-signup-config-id-value="654321"))
    end

    it "exchanges the code and connects when there is one account and one Page" do
      api.respond(:get, "777", ->(call) {
        call.params["fields"] == "name" ? { id: "777", name: "Northwind Grocery" } : { instagram_business_account: { id: "888", username: "northwind" } }
      })

      connect

      expect(response).to redirect_to(ads_path)
      connection = project.reload.ads_connection
      expect(connection).to have_attributes(
        status: "connected", demo: false, ad_account_id: "555", page_id: "777", instagram_user_id: "888",
        meta_user_id: "900", client_business_id: "4242", currency: "INR", payment_method: true, min_daily_budget: 9000
      )
      expect(connection.token_expires_at).to be > 59.days.from_now
      expect(connection.access_token).to eq("ads-token")
      raw = AdsConnection.connection.select_value("select access_token from ads_connections where id = #{connection.id}")
      expect(raw).not_to include("ads-token")
      expect(api.writes).to be_empty
    end

    it "uses the assets Meta's signup reports" do
      connect(ad_account_ids: "555", page_ids: "777", phone_number_id: "222")

      expect(project.reload.ads_connection.ad_account_id).to eq("555")
      expect(api.requests(:get, "me/adaccounts")).to be_empty
    end

    it "lets the client choose among several, and only from what Meta shared" do
      api.respond(:get, "me/adaccounts", { data: [ { name: "One", account_id: "555" }, { name: "Two", account_id: "556" } ] })

      connect
      expect(response).to redirect_to(ads_connection_path)
      get ads_connection_path
      expect(response.body).to include("Two (556)")

      patch ads_connection_path, params: { ad_account_id: "999", page_id: "777" }
      expect(flash[:alert]).to include("from the list")

      patch ads_connection_path, params: { ad_account_id: "556", page_id: "777" }
      expect(project.reload.ads_connection).to have_attributes(ad_account_id: "556", status: "connected", pending: {})
    end

    it "refuses a signup that used another WhatsApp number" do
      connect(phone_number_id: "333")

      expect(flash[:alert]).to include("different WhatsApp number")
      expect(api.calls).to be_empty
    end

    it "reports Meta's reason when the code is refused" do
      api.fail_on(:get, "oauth/access_token", message: "This authorization code has expired")

      connect

      expect(flash[:alert]).to include("authorization code has expired")
      expect(project.reload.ads_connection).to be_nil
    end

    it "never connects a real ad account for the public demo login" do
      user.update_columns(email: User::PUBLIC_DEMO_EMAIL)

      get ads_connection_path
      expect(response.body).not_to include("Connect with Meta")
      connect

      expect(flash[:alert]).to include("public demo login")
      expect(api.calls).to be_empty
    end

    it "shows what stops the account and offers a reconnect when the token expires" do
      connect_ads(project, payment_method: false)
      get ads_connection_path
      expect(response.body).to include("Add a payment method")

      project.ads_connection.update!(payment_method: true, token_expires_at: 1.hour.ago)
      get ads_connection_path
      expect(response.body).to include("Reconnect needed", "Reconnect with Meta")
    end

    it "pauses running ads before it deletes the token" do
      connect_ads(project)
      ad = create_ad(project, state: "published")

      delete ads_connection_path

      expect(api.requests(:post, ad.meta_campaign_id).first.body).to eq("status" => "PAUSED")
      expect(project.reload.ads_connection).to be_nil
      expect(ad.reload.state).to eq("paused")
    end

    it "keeps the connection and says so loudly when pausing fails, unless told otherwise" do
      connect_ads(project)
      ad = create_ad(project, state: "published")
      api.fail_on(:post, ad.meta_campaign_id, message: "Service unavailable", times: 5)

      delete ads_connection_path

      expect(flash[:alert]).to include("could NOT pause", "still spending")
      expect(flash[:ads_manager_url]).to include("adsmanager.facebook.com", "act=555")
      expect(project.reload.ads_connection).to be_present
      follow_redirect!
      expect(response.body).to include("Open Ads Manager", "Disconnect anyway")

      delete ads_connection_path, params: { force: "1" }

      expect(flash[:alert]).to include("could NOT pause")
      expect(project.reload.ads_connection).to be_nil
    end

    it "keeps agents out" do
      membership = project.memberships.find_by(user: user)
      membership.update_columns(role: "agent")

      get ads_path
      expect(response).to redirect_to(inbox_path)
      connect
      expect(api.calls).to be_empty
    end
  end
end
