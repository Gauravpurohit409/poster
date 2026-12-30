class RegisterApprovedNameJob < ApplicationJob
  def perform(account_id, requested_name)
    account = WhatsappAccount.find_by(id: account_id)
    return if account.nil? || account.demo_mode? || !account.live?

    profile = WhatsappProfile.ensure_for(account)
    name = requested_name.to_s
    return if profile.name_registered_at.present? && profile.name_registered_for.to_s == name

    pin = pin_for(account)
    Meta::Client.new(account).register_phone(pin)
    profile.update!(name_registered_at: Time.current, name_registered_for: name)
  rescue Meta::Client::Error => error
    account&.update!(reconnect_required: true) if error.token_problem?
    raise
  end

  private

  def pin_for(account)
    return account.registration_pin if account.registration_pin.present?

    pin = format("%06d", SecureRandom.random_number(1_000_000))
    account.update!(registration_pin: pin, pin_phone_number_id: account.phone_number_id)
    pin
  end
end
