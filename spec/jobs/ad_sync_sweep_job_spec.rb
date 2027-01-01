require "rails_helper"

RSpec.describe AdSyncSweepJob do
  include_context "ads configured"

  let(:project) { create(:user).primary_project }
  let!(:api) { fake_marketing_api }

  before do
    go_live(project)
    connect_ads(project)
  end

  it "reads every due ad of an account in two requests" do
    first = create_ad(project, state: "published", effective_status: "PENDING_REVIEW")
    second = create_ad(project, state: "published")
    api.respond(:get, "", {
      first.meta_ad_id => { effective_status: "ACTIVE" },
      second.meta_ad_id => { effective_status: "DISAPPROVED", issues_info: [ { error_summary: "Rejected text" } ] }
    })
    api.respond(:get, "act_555/insights", { data: [ { campaign_id: first.meta_campaign_id, impressions: "10", reach: "9", clicks: "2", spend: "4.5" } ] })

    described_class.perform_now

    expect(api.calls.size).to eq(2)
    expect(first.reload).to have_attributes(effective_status: "ACTIVE", impressions: 10, spend: BigDecimal("4.5"))
    expect(second.reload).to have_attributes(effective_status: "DISAPPROVED", review_feedback: [ "Rejected text" ])

    described_class.perform_now
    expect(api.calls.size).to eq(2)
  end

  it "backs off when Meta throttles" do
    create_ad(project, state: "published")
    api.fail_on(:get, "", code: 17, subcode: 2446079, message: "User request limit reached")

    described_class.perform_now

    expect(project.ads_connection.reload.throttled_until).to be > 4.minutes.from_now
    project.ads.update_all(synced_at: nil)
    expect { described_class.perform_now }.not_to change { api.calls.size }
  end

  it "asks for a reconnect when the token has expired, without calling Meta" do
    project.ads_connection.update!(token_expires_at: 1.minute.ago)
    create_ad(project, state: "published")

    described_class.perform_now

    expect(project.ads_connection.reload.status).to eq("reconnect_required")
    expect(api.calls).to be_empty
  end

  it "marks an interrupted setup so it can be resumed" do
    ad = create_ad(project, state: "creating", claimed_at: 10.minutes.ago)

    described_class.perform_now

    expect(ad.reload.state).to eq("create_failed")
    expect(ad).to be_resumable
  end
end
