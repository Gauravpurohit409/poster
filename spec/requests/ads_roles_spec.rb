require "rails_helper"

RSpec.describe "Ads across projects, roles and memberships", type: :request do
  include Devise::Test::IntegrationHelpers
  include_context "ads configured"

  let(:owner) { create(:user) }
  let(:project) { owner.primary_project }
  let(:manager) { member("manager") }
  let!(:api) { fake_marketing_api }

  before { go_live(project) }

  def member(role)
    user = create(:user)
    user.primary_project.destroy!
    project.memberships.create!(user: user, role: role)
    User.find(user.id)
  end

  def membership(user)
    project.memberships.find_by!(user: user)
  end

  def connected_by_manager
    connect_ads(project, connected_by: manager)
    create_ad(project, state: "published")
  end

  def pauses(ad)
    api.requests(:post, ad.meta_campaign_id).select { |call| call.body["status"] == "PAUSED" }
  end

  it "keeps each project's connection and ads apart for someone in both" do
    connect_ads(project)
    ad = create_ad(project, state: "published")
    second = Project.create!(name: "Second shop")
    owner.memberships.create!(project: second, role: "owner")
    second.ensure_defaults!
    sign_in owner

    post switch_project_path(second)
    get ads_path
    expect(response.body).to include("Connect ads")
    expect(response.body).not_to include(ad.name)
    post pause_ad_path(ad)
    expect(response).to have_http_status(:not_found)
    delete ads_connection_path

    expect(project.reload.ads_connection).to be_present
    expect(ad.reload.state).to eq("published")
    expect(api.calls).to be_empty
  end

  it "lets a manager spend, as with campaigns" do
    connect_ads(project)
    ad = create_ad(project)
    sign_in manager

    post publish_ad_path(ad), params: { confirm_spend: "1" }

    expect(ad.reload.state).to eq("published")
  end

  it "lets an agent neither see nor spend" do
    connect_ads(project)
    ad = create_ad(project)
    sign_in member("agent")

    [
      -> { get ads_path }, -> { get new_ad_path }, -> { get ad_path(ad) }, -> { get ads_connection_path },
      -> { post publish_ad_path(ad), params: { confirm_spend: "1" } }, -> { post pause_ad_path(ad) },
      -> { delete ad_path(ad) }, -> { delete ads_connection_path }
    ].each do |request|
      request.call
      expect(response).to redirect_to(inbox_path)
    end
    expect(api.calls).to be_empty
    expect(ad.reload.state).to eq("ready")
  end

  it "pauses ads and drops the token when the member who connected them is removed" do
    ad = connected_by_manager
    sign_in owner

    delete manage_member_path(membership(manager))

    expect(pauses(ad).size).to eq(1)
    expect(ad.reload.state).to eq("paused")
    expect(project.ads_connection.reload).to have_attributes(access_token: nil, connected_by_id: nil, status: "reconnect_required")
    expect(flash[:notice]).to include("ads need to be reconnected", "1 running ad paused")

    get ads_path
    expect(response.body).to include("no longer manages this project")
  end

  it "does the same when that member becomes an agent" do
    ad = connected_by_manager
    sign_in owner

    patch manage_member_path(membership(manager)), params: { role: "agent" }

    expect(ad.reload.state).to eq("paused")
    expect(project.ads_connection.reload.access_token).to be_nil
  end

  it "leaves ads alone when the change is to someone else, or keeps them a manager" do
    ad = connected_by_manager
    other = member("manager")
    sign_in owner

    delete manage_member_path(membership(other))
    patch manage_member_path(membership(manager)), params: { role: "owner" }

    expect(ad.reload.state).to eq("published")
    expect(project.ads_connection.reload.access_token).to eq("ads-token")
  end

  it "pauses ads when the member who connected them deletes their login" do
    ad = connected_by_manager

    manager.destroy!

    expect(pauses(ad).size).to eq(1)
    expect(ad.reload.state).to eq("paused")
    expect(project.ads_connection.reload).to have_attributes(access_token: nil, connected_by_id: nil)
  end

  it "warns the person deleting their login when a pause fails" do
    ad = connected_by_manager
    api.fail_on(:post, ad.meta_campaign_id, message: "Service unavailable", times: 5)
    sign_in manager

    delete user_registration_path

    expect(User.exists?(manager.id)).to be(false)
    expect(flash[:alert]).to include("could NOT pause", "still spending")
    expect(ad.reload.pause_error).to start_with("Service unavailable")
  end

  it "says loudly when a removal could not pause, keeps the token for a retry and blocks publishing" do
    ad = connected_by_manager
    draft = create_ad(project)
    api.fail_on(:post, ad.meta_campaign_id, message: "Service unavailable")
    sign_in owner

    delete manage_member_path(membership(manager))

    expect(flash[:alert]).to include("could NOT pause", "still spending")
    expect(flash[:ads_manager_url]).to include("adsmanager")
    expect(project.ads_connection.reload.access_token).to eq("ads-token")

    post publish_ad_path(draft), params: { confirm_spend: "1" }
    expect(flash[:alert]).to include("no longer manages this project")
    expect(draft.reload.state).to eq("ready")

    post pause_ad_path(ad)
    expect(ad.reload.state).to eq("paused")
  end

  it "drops only an unfinished signup when its author leaves" do
    connect_ads(project)
    ad = create_ad(project, state: "published")
    project.ads_connection.update!(pending_access_token: "half", pending: { "connected_by_id" => manager.id })
    sign_in owner

    delete manage_member_path(membership(manager))

    expect(project.ads_connection.reload).to have_attributes(access_token: "ads-token", pending_access_token: nil, pending: {})
    expect(ad.reload.state).to eq("published")
  end
end
