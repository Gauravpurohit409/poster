require "rails_helper"

RSpec.describe Campaigns::RecipientQuery do
  it "keeps delivered and read recipients on the delivered funnel" do
    user = create(:user)
    template = create(:template, user: user, status: "approved")
    campaign = user.campaigns.create!(name: "Pickup", template: template, status: "completed", total_recipients: 3)
    campaign.recipients.create!(phone_number: "919830001111", status: "delivered", delivered_at: Time.current)
    campaign.recipients.create!(phone_number: "919830002222", status: "read", delivered_at: Time.current, read_at: Time.current)
    campaign.recipients.create!(phone_number: "919830000000", status: "failed")

    query = described_class.new(campaign, funnel: "delivered")

    expect(query.relation.map(&:phone_number)).to contain_exactly("919830001111", "919830002222")
  end
end
