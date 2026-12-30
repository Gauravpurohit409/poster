require "rails_helper"

RSpec.describe Profiles::UsernameRules do
  it "accepts a normal username" do
    expect(described_class.valid?("northwind.grocery")).to be(true)
  end

  it "rejects names that look like domains" do
    expect(described_class.errors("shop.com")).to include("must not end with a domain such as .com")
  end

  it "rejects names without a letter" do
    expect(described_class.valid?("12345")).to be(false)
  end
end
