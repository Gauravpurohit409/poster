require "rails_helper"

RSpec.describe Ads::Publisher do
  include_context "ads configured"

  let(:user) { create(:user) }
  let(:project) { user.primary_project }
  let!(:api) { fake_marketing_api }

  before do
    go_live(project)
    connect_ads(project)
  end

  def statuses
    api.requests(:post, /\A[sac]-\d+\z/).map { |call| [ call.path.first, call.body["status"] ] }
  end

  it "activates the campaign last" do
    ad = create_ad(project)

    described_class.new(ad).publish

    expect(statuses).to eq([ [ "a", "ACTIVE" ], [ "s", "ACTIVE" ], [ "c", "ACTIVE" ] ])
    expect(ad.reload).to have_attributes(state: "published", effective_status: "PENDING_REVIEW")
    expect(ad.published_at).to be_present
  end

  it "will not publish twice" do
    ad = create_ad(project)
    described_class.new(ad).publish

    expect { described_class.new(Ad.find(ad.id)).publish }.to raise_error(described_class::Failure, /already/)
    expect(statuses.size).to eq(3)
  end

  it "publishes only once when a second request holds a stale copy" do
    ad = create_ad(project)
    stale = Ad.find(ad.id)
    described_class.new(ad).publish

    expect { described_class.new(stale).publish }.to raise_error(described_class::Failure, /already/)
    expect(statuses.size).to eq(3)
  end

  it "stops the campaign and reports it when Meta refuses to publish" do
    ad = create_ad(project)
    api.fail_on(:post, ad.meta_adset_id, message: "Your account has unpaid charges")

    expect { described_class.new(ad).publish }.to raise_error(described_class::Failure, /not spending.*unpaid charges/)
    expect(statuses.last).to eq([ "c", "PAUSED" ])
    expect(ad.reload.state).to eq("ready")
  end

  it "says it may be spending when Meta cannot confirm either way" do
    ad = create_ad(project)
    api.fail_on(:post, ad.meta_campaign_id, message: "Service unavailable", times: 2)

    expect { described_class.new(ad).publish }.to raise_error(described_class::Failure, /may be spending/)
    expect(ad.reload.state).to eq("published")
    expect(project.ads.may_be_spending).to include(ad)
  end

  it "refuses without a preview, after the end date, or for an old number" do
    unpreviewed = create_ad(project, previewed_at: nil)
    ended = create_ad(project, end_at: 1.hour.ago)
    old_number = create_ad(project, phone_number_id: "999")

    expect { described_class.new(unpreviewed).publish }.to raise_error(described_class::Failure, /preview/)
    expect { described_class.new(ended).publish }.to raise_error(described_class::Failure, /end date/)
    expect { described_class.new(old_number).publish }.to raise_error(described_class::Failure, /no longer uses/)
    expect(api.writes).to be_empty
  end

  describe "when the means to publish are taken away mid-publish" do
    def publish_after(ad)
      publisher = described_class.new(ad)
      allow(publisher).to receive(:claim).and_wrap_original do |claim|
        yield
        claim.call
      end
      expect { publisher.publish }.to raise_error(described_class::Failure, /was not published/)
      expect(statuses).not_to include([ "c", "ACTIVE" ])
      expect(ad.reload.state).to eq("ready")
    end

    it "does not activate after ads were disconnected" do
      publish_after(create_ad(project)) { Ads::Connector.new(project: Project.find(project.id)).disconnect }
    end

    it "does not activate after the member who connected ads was removed" do
      manager = create(:user)
      membership = project.memberships.create!(user: manager, role: "manager")
      project.ads_connection.update!(connected_by: manager)

      publish_after(create_ad(project)) { membership.destroy! }
    end

    it "does not activate after the WhatsApp number changed" do
      publish_after(create_ad(project)) { project.whatsapp_account.reload.update!(phone_number_id: "333") }
    end
  end

  it "does not let an ad on another ad account hold the connection in place" do
    stranded = create_ad(project, state: "published", ad_account_id: "999")

    result = Ads::Connector.new(project: project).disconnect

    expect(result.failed).to eq([ stranded ])
    expect(AdsConnection.where(project_id: project.id)).to be_empty
  end

  it "rechecks the ad account before spending" do
    ad = create_ad(project)
    api.respond(:get, "act_555", { name: "Northwind ads", account_status: 2, currency: "INR", timezone_name: "Asia/Kolkata", funding_source: "99" })

    expect { described_class.new(ad).publish }.to raise_error(described_class::Failure, /disabled/)
    expect(api.writes).to be_empty
  end

  it "refuses to spend once WhatsApp is no longer live, or for the public demo login" do
    ad = create_ad(project)
    project.whatsapp_account.update!(restricted: true)
    expect { described_class.new(ad).publish }.to raise_error(described_class::Failure, /live WhatsApp number/)

    project.whatsapp_account.update!(restricted: false)
    create(:user, email: User::PUBLIC_DEMO_EMAIL).memberships.create!(project: project, role: "manager")
    expect { described_class.new(ad).publish }.to raise_error(described_class::Failure, /public demo login/)
    expect(api.writes).to be_empty
  end

  it "pauses at the campaign" do
    ad = create_ad(project, state: "published")

    expect(described_class.new(ad).pause).to be(true)
    expect(statuses).to eq([ [ "c", "PAUSED" ] ])
    expect(ad.reload).to have_attributes(state: "paused", effective_status: "CAMPAIGN_PAUSED")
  end

  it "records why a pause failed and leaves the ad as possibly spending" do
    ad = create_ad(project, state: "published")
    api.fail_on(:post, ad.meta_campaign_id, message: "Session has expired", code: 190)

    expect(described_class.new(ad).pause).to be(false)
    expect(ad.reload).to have_attributes(state: "published", pause_error: start_with("Session has expired"))
    expect(project.ads_connection.reload.status).to eq("reconnect_required")
  end

  it "never sends a demo ad to Meta" do
    project.ads_connection.destroy!
    project.whatsapp_account.release_meta_connection!
    project.reload
    connect_ads(project, demo: true)
    ad = create_ad(project)

    described_class.new(ad).publish
    described_class.new(ad).pause

    expect(api.calls).to be_empty
  end
end
