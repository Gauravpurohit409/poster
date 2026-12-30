require "rails_helper"

RSpec.describe "Profile webhooks" do
  it "applies an approved display name and queues re-registration" do
    account = create(:user).whatsapp_account
    account.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok", display_phone: "+91 33 4000 2210", registration_pin: "123456")
    WhatsappProfile.ensure_for(account)
    event = WebhookEvent.create!(
      event_type: "phone_number_name_update",
      payload: {
        "waba_id" => "111",
        "value" => {
          "display_phone_number" => "913340002210",
          "decision" => "APPROVED",
          "requested_verified_name" => "Northwind Market",
          "rejection_reason" => nil
        }
      }
    )

    expect { ProcessWebhookJob.perform_now(event.id) }.to have_enqueued_job(RegisterApprovedNameJob).with(account.id, "Northwind Market")
    expect(account.whatsapp_profile.reload.display_name).to eq("Northwind Market")
    expect(event.reload).to be_processed
  end

  it "stores a rejection reason" do
    account = create(:user).whatsapp_account
    account.update!(waba_id: "111", display_phone: "913340002210")
    event = WebhookEvent.create!(
      event_type: "phone_number_name_update",
      payload: {
        "waba_id" => "111",
        "value" => { "display_phone_number" => "913340002210", "decision" => "REJECTED", "requested_verified_name" => "X", "rejection_reason" => "NAME_NOT_CONSISTENT" }
      }
    )

    ProcessWebhookJob.perform_now(event.id)

    expect(account.reload.whatsapp_profile.name_rejection_reason).to match(/branding/)
  end

  it "ignores a name update whose display number does not match" do
    account = create(:user).whatsapp_account
    account.update!(waba_id: "111", display_phone: "911111111111")
    profile = WhatsappProfile.ensure_for(account)
    event = WebhookEvent.create!(
      event_type: "phone_number_name_update",
      payload: {
        "waba_id" => "111",
        "value" => { "display_phone_number" => "922222222222", "decision" => "APPROVED", "requested_verified_name" => "Other" }
      }
    )

    ProcessWebhookJob.perform_now(event.id)

    expect(profile.reload.display_name).not_to eq("Other")
  end

  it "records a revoked username" do
    account = create(:user).whatsapp_account
    account.update!(waba_id: "111", display_phone: "913340002210")
    profile = WhatsappProfile.ensure_for(account)
    event = WebhookEvent.create!(
      event_type: "business_username_updates",
      payload: {
        "waba_id" => "111",
        "value" => { "display_phone_number" => "913340002210", "status" => "deleted", "context" => "revoked" }
      }
    )

    ProcessWebhookJob.perform_now(event.id)

    expect(profile.reload.username).to be_nil
    expect(profile.username_context).to eq("revoked")
  end

  it "re-registers once after approval" do
    account = create(:user).whatsapp_account
    account.update!(demo_mode: false, waba_id: "111", phone_number_id: "222", access_token: "tok", registration_pin: "654321")
    profile = WhatsappProfile.ensure_for(account)
    client = instance_double(Meta::Client)
    allow(Meta::Client).to receive(:new).and_return(client)
    expect(client).to receive(:register_phone).with("654321").once.and_return("success" => true)

    RegisterApprovedNameJob.perform_now(account.id, "Northwind Market")
    RegisterApprovedNameJob.perform_now(account.id, "Northwind Market")

    expect(profile.reload.name_registered_for).to eq("Northwind Market")
  end
end
