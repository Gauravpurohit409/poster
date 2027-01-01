require "rails_helper"

RSpec.describe Ads::Money do
  it "uses Meta's currency offsets, which differ from ISO minor units" do
    expect(described_class.to_minor("500", "INR")).to eq(50_000)
    expect(described_class.to_minor("12.5", "USD")).to eq(1_250)
    expect(described_class.to_minor("500", "JPY")).to eq(500)
    expect(described_class.to_minor("500", "HUF")).to eq(500)
    expect(described_class.to_minor("500", "TWD")).to eq(500)
    expect(described_class.format_minor(50_000, "INR")).to eq("INR 500.00")
    expect(described_class.format_minor(1_500, "JPY")).to eq("JPY 1,500")
  end

  it "refuses amounts a currency cannot express and unknown currencies" do
    expect(described_class.to_minor("10.5", "JPY")).to be_nil
    expect(described_class.to_minor("-4", "INR")).to be_nil
    expect(described_class.to_minor("1e5", "INR")).to be_nil
    expect(described_class.supported?("XXX")).to be(false)
    expect { described_class.offset("XXX") }.to raise_error(ArgumentError)
  end
end
