module CampaignsHelper
  def campaign_results_path(campaign, query, extra = {})
    campaign_path(campaign, query.filter_params.merge(extra).compact)
  end

  def campaign_export_path_for(campaign, query)
    export_campaign_path(campaign, query.filter_params)
  end

  def recipient_display_name(recipient, names = {})
    names[recipient.phone_number].presence ||
      recipient.parameters.to_h.stringify_keys["body_1"].presence ||
      "—"
  end

  def campaign_contact_names(campaign, recipients)
    phones = recipients.map(&:phone_number)
    return {} if phones.empty?
    return {} unless defined?(Contact) && Contact.table_exists?

    Contact.where(user_id: campaign.user_id, phone_number: phones).pluck(:phone_number, :name).to_h
  rescue StandardError
    {}
  end

  def campaign_failure_reason(recipient)
    return if recipient.error_message.blank? && recipient.error_code.blank?

    [ recipient.error_code, recipient.error_message ].compact_blank.join(" · ")
  end
end
