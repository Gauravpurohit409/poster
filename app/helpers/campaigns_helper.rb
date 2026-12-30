module CampaignsHelper
  STATUS_CHIPS = [
    [ nil, "All" ],
    [ "draft", "Draft" ],
    [ "scheduled", "Scheduled" ],
    [ "active", "Active" ],
    [ "completed", "Completed" ],
    [ "paused", "Paused" ],
    [ "stopped", "Stopped" ],
    [ "failed", "Failed" ]
  ].freeze

  RANGE_OPTIONS = [
    [ "Any date", "" ],
    [ "Today", "today" ],
    [ "Last 7 days", "7d" ],
    [ "Last 30 days", "30d" ],
    [ "Custom", "custom" ]
  ].freeze

  def campaign_list_params(list, extra = {})
    {
      q: list.query,
      status: list.status,
      range: list.range,
      from: list.from&.iso8601,
      to: list.to&.iso8601,
      sort: list.sort,
      dir: list.direction,
      per: list.per_page,
      page: list.page
    }.merge(extra).compact_blank
  end

  def campaign_status_label(campaign)
    campaign.running? || campaign.status == "active" ? "Sending" : campaign.status.to_s.humanize
  end

  def campaign_status_pill(campaign)
    stored = campaign.running? ? "running" : campaign.status.to_s
    palette = {
      "draft" => "bg-[#eef2f0] text-[#4d5b54]",
      "scheduled" => "bg-[#fff4d8] text-[#8a5a10]",
      "running" => "bg-[#e7f6ee] text-[#0e733c]",
      "active" => "bg-[#e7f6ee] text-[#0e733c]",
      "completed" => "bg-[#e5f6ec] text-[#0f7a3e]",
      "paused" => "bg-[#fff4d8] text-[#8a5a10]",
      "stopped" => "bg-[#eef2f0] text-[#4d5b54]",
      "failed" => "bg-[#fde8e4] text-[#9f2d2d]"
    }
    classes = palette.fetch(stored, "bg-[#eef2f0] text-[#4d5b54]")
    tag.span(campaign_status_label(campaign), class: "inline-flex items-center rounded-full px-2.5 py-1 text-xs font-medium #{classes}")
  end

  def campaign_metric(count, denominator)
    count = count.to_i
    denominator = denominator.to_i
    percent = denominator.positive? ? ((count * 100.0) / denominator).round : 0
    "#{number_with_delimiter(count)} (#{percent}%)"
  end

  def campaign_sort_link(list, column, label)
    active = list.sort == column
    next_dir = if active
      list.direction == "asc" ? "desc" : "asc"
    elsif column == "created_at"
      "desc"
    else
      "asc"
    end
    aria = active ? (list.direction == "asc" ? "ascending" : "descending") : "none"
    indicator = if active
      list.direction == "asc" ? " ↑" : " ↓"
    else
      ""
    end

    link_to campaigns_path(campaign_list_params(list, sort: column, dir: next_dir, page: 1)),
      class: "inline-flex items-center gap-1 hover:text-[#0e733c]",
      aria: { sort: aria } do
      safe_join([ label, indicator ])
    end
  end

  def campaign_chip_class(active)
    if active
      "rounded-lg bg-[#128c4a] px-3 py-1.5 text-sm font-medium text-white"
    else
      "rounded-lg bg-white px-3 py-1.5 text-sm font-medium text-[#1b2420] ring-1 ring-[#d7e0db] hover:bg-[#f4f8f5]"
    end
  end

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

    Contact.where(project_id: campaign.project_id, phone_number: phones).pluck(:phone_number, :name).to_h
  rescue StandardError
    {}
  end

  def campaign_failure_reason(recipient)
    return if recipient.error_message.blank? && recipient.error_code.blank?

    [ recipient.error_code, recipient.error_message ].compact_blank.join(" · ")
  end
end
