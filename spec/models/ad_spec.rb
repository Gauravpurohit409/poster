require "rails_helper"

RSpec.describe Ad do
  let(:project) { create(:user).primary_project }

  before { connect_ads(project, demo: true) }

  def errors_for(**attributes)
    ad = build_ad(project, **attributes)
    ad.valid?
    ad.errors.full_messages
  end

  it "accepts a complete ad and converts the budget and end date" do
    ad = build_ad(project, daily_budget_input: "1,250.50", end_date: Date.current + 3)

    expect(ad).to be_valid
    expect(ad.daily_budget_minor).to eq(125_050)
    expect(ad.end_at.in_time_zone("Asia/Kolkata").strftime("%F %H:%M")).to eq("#{Date.current + 3} 23:59")
    expect(ad.meta_name).to eq("Festive offer · poster-#{ad.ref}")
  end

  it "refuses a budget under the account minimum or one that is not an amount" do
    expect(errors_for(daily_budget_input: "50")).to include("Daily budget must be at least INR 90.00, this ad account's minimum")
    expect(errors_for(daily_budget_input: "lots")).to include("Daily budget must be an amount in INR, with a dot for any decimals")
  end

  it "requires an end date between tomorrow and ninety days out" do
    expect(errors_for(end_date: nil)).to include("End date is required")
    expect(errors_for(end_date: Date.current)).to include("End date must be between tomorrow and 90 days from now")
    expect(errors_for(end_date: Date.current + 91)).to include("End date must be between tomorrow and 90 days from now")
  end

  it "requires a PNG or JPEG image" do
    ad = project.ads.new(ad_attributes(project.ads_connection))
    expect(ad).not_to be_valid
    expect(ad.errors.full_messages).to include("Image is required")

    ad.image.attach(MediaFiles.attachable(:pdf))
    ad.valid?
    expect(ad.errors.full_messages.join).to match(/Image must be PNG or JPEG for image ads/)
  end

  it "limits targeting for special ad categories" do
    errors = errors_for(special_ad_category: "HOUSING", age_min: 25, gender: "women", city_key: "k", city_name: "Kolkata", radius_km: 20)

    expect(errors).to include("Meta does not allow age or gender targeting for housing ads")
    expect(errors).to include("Radius km must be between 25 and 80 km")
    expect(errors_for(special_ad_category: "HOUSING", city_key: "k", city_name: "Kolkata", radius_km: 25)).to be_empty
  end

  it "blocks targeting that needs an identity check Poster does not support" do
    expect(errors_for(country: "SG").join).to include("Singapore need a verified advertiser identity")
    expect(errors_for(country: "TW").join).to include("Taiwan")
    expect(errors_for(country: "IN", special_ad_category: "FINANCIAL_PRODUCTS_SERVICES").join).to include("Financial and securities ads shown in India")
    expect(errors_for(country: "IN")).to be_empty
  end

  it "requires the payer and beneficiary for the EU" do
    expect(errors_for(country: "DE")).to include("Payer is required for ads shown in the EU", "Beneficiary is required for ads shown in the EU")
    expect(errors_for(country: "DE", dsa_payor: "Northwind", dsa_beneficiary: "Northwind")).to be_empty
  end

  it "requires a city chosen from the list when one is typed" do
    expect(errors_for(city_name: "Kolkata")).to include("City must be picked from the list, or left empty")
  end

  it "says what it is doing from its state and Meta's status" do
    ad = create_ad(project, state: "published", effective_status: "DISAPPROVED")
    expect(ad.status_label).to eq("Rejected")

    ad.update!(effective_status: "CAMPAIGN_PAUSED")
    expect(ad.status_label).to eq("Paused in Ads Manager")

    ad.update!(effective_status: "ACTIVE", end_at: 1.minute.ago)
    expect(ad.status_label).to eq("Ended")
  end

  it "counts as possibly spending until it is paused or ends" do
    published = create_ad(project, state: "published")
    publishing = create_ad(project, state: "publishing")
    resumed_elsewhere = create_ad(project, state: "paused", effective_status: "ACTIVE")
    create_ad(project, state: "ready")
    create_ad(project, state: "paused", effective_status: "CAMPAIGN_PAUSED")
    create_ad(project, state: "published", end_at: 1.hour.ago)

    expect(project.ads.may_be_spending).to contain_exactly(published, publishing, resumed_elsewhere)
  end
end
