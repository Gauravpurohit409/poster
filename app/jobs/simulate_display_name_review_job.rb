class SimulateDisplayNameReviewJob < ApplicationJob
  def perform(profile_id)
    profile = WhatsappProfile.find_by(id: profile_id)
    return if profile.nil?
    return unless profile.whatsapp_account.demo_mode?
    return unless profile.new_name_status.to_s.upcase == "PENDING_REVIEW"

    requested = profile.new_display_name.to_s
    if requested.downcase.include?("reject")
      profile.update!(
        new_name_status: "DECLINED",
        name_rejection_reason: Profiles::ApplyNameUpdate::REJECTION_REASONS["NAME_FORMAT_UNACCEPTABLE"]
      )
    else
      profile.update!(
        display_name: requested,
        name_status: "APPROVED",
        new_display_name: nil,
        new_name_status: nil,
        name_rejection_reason: nil,
        name_registered_at: Time.current,
        name_registered_for: requested
      )
    end
  end
end
