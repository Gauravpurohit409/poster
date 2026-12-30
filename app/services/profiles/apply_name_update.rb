module Profiles
  class ApplyNameUpdate
    REJECTION_REASONS = {
      "NAME_EMPLOYEE_ISSUE" => "The display name included a person's name or employee identifier.",
      "NAME_ENDCLIENT_NOTRELATED" => "The display name included an unrelated business's name.",
      "NAME_FORMAT_UNACCEPTABLE" => "The display name used an unacceptable format.",
      "NAME_INDIVIDUAL_ISSUE" => "The display name included a person's name or employee identifier.",
      "NAME_NOT_CONSISTENT" => "The display name was not consistent with the business's branding.",
      "UNKNOWN" => "Meta rejected the display name for an unknown reason. Contact support."
    }.freeze

    def self.call(payload)
      new(payload).call
    end

    def initialize(payload)
      @payload = payload
    end

    def call
      account = AccountMatch.call(@payload)
      return if account.nil?

      profile = WhatsappProfile.ensure_for(account)
      case decision
      when "APPROVED"
        profile.update!(
          display_name: requested_name.presence || profile.display_name,
          name_status: "APPROVED",
          new_display_name: nil,
          new_name_status: nil,
          name_rejection_reason: nil
        )
        RegisterApprovedNameJob.perform_later(account.id, requested_name.presence || profile.display_name)
      when "REJECTED"
        profile.update!(
          new_display_name: requested_name.presence || profile.new_display_name,
          new_name_status: "DECLINED",
          name_status: profile.name_status.presence || "DECLINED",
          name_rejection_reason: rejection_text
        )
      when "PENDING", "DEFERRED"
        profile.update!(
          new_display_name: requested_name.presence || profile.new_display_name,
          new_name_status: decision == "DEFERRED" ? "PENDING_REVIEW" : "PENDING_REVIEW"
        )
      end
    end

    private

    def value
      @value ||= @payload["value"].is_a?(Hash) ? @payload["value"] : {}
    end

    def decision
      value["decision"].to_s.upcase
    end

    def requested_name
      value["requested_verified_name"].to_s
    end

    def rejection_text
      reason = value["rejection_reason"].to_s
      REJECTION_REASONS[reason].presence || reason.presence
    end
  end
end
