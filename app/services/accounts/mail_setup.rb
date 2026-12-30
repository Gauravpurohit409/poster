module Accounts
  module MailSetup
    module_function

    # Temporary: signup does not send confirmation mail, so confirmation cannot
    # gate sign-in. SMTP_ADDRESS still controls whether production mail is configured.
    def confirmation_required?
      false
    end

    def apply!
      return if confirmation_required?

      Devise.allow_unconfirmed_access_for = nil
      return unless Rails.env.production?

      Rails.logger.warn("Signup confirmation mail is paused, so new accounts can sign in without confirming their email.")
    end
  end
end
