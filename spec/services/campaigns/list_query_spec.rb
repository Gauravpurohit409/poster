require "rails_helper"

RSpec.describe Campaigns::ListQuery do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user) }
  let(:template) { create(:template, user: user, status: "approved", name: "order_ready") }

  def create_campaign(name, **attrs)
    user.campaigns.create!({ name: name, template: template, status: "draft" }.merge(attrs))
  end

  it "searches campaign names with a partial match" do
    create_campaign("Saturday pickup reminders")
    create_campaign("Evening restock ping")

    result = described_class.new(user, q: "pickup").call

    expect(result.campaigns.map(&:name)).to eq([ "Saturday pickup reminders" ])
    expect(result.status_counts["all"]).to eq(1)
  end

  it "counts chips from the current search and maps running campaigns to Active" do
    create_campaign("Pickup draft", status: "draft")
    create_campaign("Pickup live", status: "running")
    create_campaign("Restock live", status: "running")

    result = described_class.new(user, q: "Pickup").call

    expect(result.status_counts["all"]).to eq(2)
    expect(result.status_counts["draft"]).to eq(1)
    expect(result.status_counts["active"]).to eq(1)
    expect(result.status_counts["completed"]).to eq(0)
  end

  it "filters by created date presets" do
    travel_to Time.zone.parse("2026-12-30 12:00") do
      create_campaign("Today send", created_at: Time.zone.parse("2026-12-30 09:00"))
      create_campaign("Last week send", created_at: Time.zone.parse("2026-12-24 09:00"))
      create_campaign("Old send", created_at: Time.zone.parse("2026-11-01 09:00"))

      today = described_class.new(user, range: "today").call
      week = described_class.new(user, range: "7d").call

      expect(today.campaigns.map(&:name)).to eq([ "Today send" ])
      expect(week.campaigns.map(&:name)).to contain_exactly("Today send", "Last week send")
    end
  end

  it "sorts by created at newest first by default and paginates on the server" do
    12.times { |index| create_campaign("Campaign #{index}", created_at: index.hours.ago) }

    first = described_class.new(user, per: 10, page: 1).call
    second = described_class.new(user, per: 10, page: 2).call

    expect(first.campaigns.map(&:name)).to eq((0..9).map { |index| "Campaign #{index}" })
    expect(first.total_count).to eq(12)
    expect(first.range_start).to eq(1)
    expect(first.range_end).to eq(10)
    expect(second.campaigns.map(&:name)).to eq([ "Campaign 10", "Campaign 11" ])
    expect(second.range_start).to eq(11)
    expect(second.range_end).to eq(12)
  end

  it "counts replies from inbound messages after the campaign started" do
    campaign = create_campaign("Saturday pickup reminders", status: "completed", started_at: 2.hours.ago, total_recipients: 2, delivered_count: 2)
    campaign.recipients.create!(phone_number: "919830001111", status: "delivered")
    campaign.recipients.create!(phone_number: "919830002222", status: "delivered")
    InboundMessage.create!(whatsapp_account: user.whatsapp_account, wa_message_id: "reply-1", from_number: "919830001111", body: "Thanks", received_at: 1.hour.ago)
    InboundMessage.create!(whatsapp_account: user.whatsapp_account, wa_message_id: "old-1", from_number: "919830002222", body: "Earlier", received_at: 3.hours.ago)

    result = described_class.new(user, {}).call

    expect(result.campaigns.first.replies_count).to eq(1)
  end

  it "builds a 30-day KPI window from campaign counters and inbound replies" do
    travel_to Time.zone.parse("2026-12-30 12:00") do
      create_campaign("Recent", created_at: 2.days.ago, sent_count: 10, delivered_count: 8, read_count: 4)
      create_campaign("Stale", created_at: 40.days.ago, sent_count: 50, delivered_count: 50, read_count: 50)
      InboundMessage.create!(whatsapp_account: user.whatsapp_account, wa_message_id: "kpi-1", from_number: "919830001111", body: "Hi", received_at: 1.day.ago)
      InboundMessage.create!(whatsapp_account: user.whatsapp_account, wa_message_id: "kpi-old", from_number: "919830001111", body: "Old", received_at: 40.days.ago)

      kpi = described_class.new(user, {}).call.kpi

      expect(kpi[:window_days]).to eq(30)
      expect(kpi[:sent]).to eq(10)
      expect(kpi[:delivered]).to eq(8)
      expect(kpi[:read]).to eq(4)
      expect(kpi[:replied]).to eq(1)
      expect(kpi[:delivery_rate]).to eq(80)
      expect(kpi[:read_rate]).to eq(50)
      expect(kpi[:reply_rate]).to eq(13)
    end
  end
end
