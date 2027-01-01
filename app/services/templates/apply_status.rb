module Templates
  class ApplyStatus
    EVENTS = {
      "APPROVED" => "approved",
      "REJECTED" => "rejected",
      "PENDING" => "pending",
      "PAUSED" => "paused",
      "DISABLED" => "disabled",
      "FLAGGED" => "flagged",
      "ARCHIVED" => "archived",
      "REINSTATED" => "approved",
      "PENDING_DELETION" => "archived",
      "DELETED" => "archived"
    }.freeze

    def self.call(payload)
      value = payload["value"] || payload
      template = find_template(payload, value)
      return if template.nil?

      status = EVENTS[value["event"].to_s] || value["event"].to_s.downcase
      return unless Template::STATUSES.include?(status)

      attributes = { status: status }
      if status == "rejected"
        reason = [ value["reason"], value.dig("rejection_info", "reason"), value.dig("rejection_info", "recommendation") ]
        attributes[:rejection_reason] = reason.compact_blank.join(" — ").presence
      end
      attributes[:approved_at] = Time.current if status == "approved" && template.approved_at.blank?
      attributes[:category] = value["message_template_category"] if value["message_template_category"].present? && Template::CATEGORIES.include?(value["message_template_category"])
      template.update!(attributes)
    end

    def self.find_template(payload, value)
      scope = template_scope(payload)
      return if scope.nil?

      id = value["message_template_id"].to_s
      return scope.find_by(meta_template_id: id) if id.present?

      name = value["message_template_name"]
      raw_language = value["message_template_language"].to_s
      scope.find_by(name: name, language: raw_language.tr("-", "_")) ||
        scope.find_by(name: name, language: raw_language)
    end

    def self.template_scope(payload)
      waba_id = payload.is_a?(Hash) ? payload["waba_id"].presence : nil
      return Template.all if waba_id.blank?

      account = WhatsappAccount.find_by(waba_id: waba_id)
      account&.project&.templates
    end
  end
end
