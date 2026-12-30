require "rails_helper"

RSpec.describe "Registration confirmation", type: :request do
  it "does not send a confirmation email and lets the new desk in" do
    expect {
      post user_registration_path, params: {
        user: { name: "Asha Menon", company: "Northwind", email: "asha@marquee.test", password: "password123", password_confirmation: "password123" }
      }
    }.not_to change { ActionMailer::Base.deliveries.size }

    user = User.find_by(email: "asha@marquee.test")
    expect(user).to be_present
    expect(user.confirmed_at).to be_nil

    get dashboard_path
    expect(response).to have_http_status(:success)
  end

  it "lets a newly registered desk sign in without confirming" do
    post user_registration_path, params: {
      user: { name: "Asha Menon", email: "asha@marquee.test", password: "password123", password_confirmation: "password123" }
    }
    delete destroy_user_session_path

    post user_session_path, params: { user: { email: "asha@marquee.test", password: "password123" } }
    expect(response).to redirect_to(dashboard_path)
  end

  it "confirms the account from a confirmation token" do
    user = create(:user, :unconfirmed, email: "asha@marquee.test")
    user.send_confirmation_instructions
    token = ActionMailer::Base.deliveries.last.body.encoded[/confirmation_token=([^"&\s]+)/, 1]

    get user_confirmation_path(confirmation_token: token)

    expect(User.find_by(email: "asha@marquee.test").confirmed_at).to be_present
    post user_session_path, params: { user: { email: "asha@marquee.test", password: "password123" } }
    expect(response).to redirect_to(dashboard_path)
  end

  it "lets an unconfirmed desk sign in" do
    create(:user, :unconfirmed, email: "pending@marquee.test")

    post user_session_path, params: { user: { email: "pending@marquee.test", password: "password123" } }

    expect(response).to redirect_to(dashboard_path)
  end

  it "locks the account after five failed sign-ins" do
    user = create(:user)

    5.times { post user_session_path, params: { user: { email: user.email, password: "wrong-password" } } }
    post user_session_path, params: { user: { email: user.email, password: "password123" } }

    expect(response).not_to redirect_to(dashboard_path)
    expect(user.reload.access_locked?).to be(true)
    expect(ActionMailer::Base.deliveries.map(&:subject).join).to match(/unlock/i)
  end

  it "unlocks the account from the email link" do
    user = create(:user)
    5.times { post user_session_path, params: { user: { email: user.email, password: "wrong-password" } } }
    token = ActionMailer::Base.deliveries.last.body.encoded[/unlock_token=([^"&\s]+)/, 1]

    get user_unlock_path(unlock_token: token)

    expect(user.reload.access_locked?).to be(false)
  end

  it "signs in an already confirmed desk" do
    user = create(:user)

    post user_session_path, params: { user: { email: user.email, password: "password123" } }

    expect(response).to redirect_to(dashboard_path)
  end
end
