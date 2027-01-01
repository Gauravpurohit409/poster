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

  it "reads commas only as thousands separators, so a decimal comma cannot inflate a budget" do
    expect(described_class.to_minor("1,000", "INR")).to eq(100_000)
    expect(described_class.to_minor("1,00,000.50", "INR")).to eq(10_000_050)
    expect(described_class.to_minor("12,345,678", "INR")).to eq(1_234_567_800)
    [ "10,50", "1,5", "0,99", "1000,00", "1.000,50" ].each do |text|
      expect(described_class.to_minor(text, "EUR")).to be_nil, text
    end
  end

  it "refuses amounts a currency cannot express and unknown currencies" do
    expect(described_class.to_minor("10.5", "JPY")).to be_nil
    expect(described_class.to_minor("-4", "INR")).to be_nil
    expect(described_class.to_minor("1e5", "INR")).to be_nil
    expect(described_class.supported?("XXX")).to be(false)
    expect { described_class.offset("XXX") }.to raise_error(ArgumentError)
  end
end
