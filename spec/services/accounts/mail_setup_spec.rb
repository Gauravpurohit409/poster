require "rails_helper"

RSpec.describe Accounts::MailSetup do
  around do |example|
    previous_access = Devise.allow_unconfirmed_access_for
    previous_smtp = ENV["SMTP_ADDRESS"]
    example.run
  ensure
    Devise.allow_unconfirmed_access_for = previous_access
    previous_smtp.nil? ? ENV.delete("SMTP_ADDRESS") : ENV["SMTP_ADDRESS"] = previous_smtp
  end

  it "does not require confirmation while signup mail is paused" do
    ENV["SMTP_ADDRESS"] = "smtp.example.com"

    expect(described_class.confirmation_required?).to be(false)
  end

  it "lets new accounts sign in without confirming" do
    described_class.apply!

    expect(Devise.allow_unconfirmed_access_for).to be_nil
  end
end
