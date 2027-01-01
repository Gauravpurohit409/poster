module WhatsappProfilesHelper
  DIALOG_TITLES = {
    "about" => "Edit about",
    "address" => "Edit address",
    "description" => "Edit description",
    "email" => "Edit email",
    "websites" => "Edit websites",
    "vertical" => "Edit category",
    "display_name" => "Edit display name",
    "username" => "Edit username",
    "oba" => "Apply for Official Business Account"
  }.freeze

  OBA_STATUS_LABELS = {
    "NOT_STARTED" => "Not started",
    "PENDING" => "Application pending",
    "UNDER_REVIEW" => "Under review",
    "APPROVED" => "Approved",
    "REJECTED" => "Rejected",
    "EXPIRED" => "Expired",
    "CANCELLED" => "Cancelled"
  }.freeze

  def profile_pencil_icon
    tag.svg(viewBox: "0 0 24 24", class: "h-4 w-4 shrink-0", fill: "none", stroke: "currentColor", "stroke-width": "1.8", "aria-hidden": true) do
      tag.path(d: "M4 20h4l10.5-10.5a2.1 2.1 0 0 0-3-3L5 17v3z", "stroke-linecap": "round", "stroke-linejoin": "round") +
        tag.path(d: "M13.5 6.5l3 3", "stroke-linecap": "round", "stroke-linejoin": "round")
    end
  end

  def profile_camera_icon
    tag.svg(viewBox: "0 0 24 24", class: "h-4 w-4 shrink-0", fill: "none", stroke: "currentColor", "stroke-width": "1.8", "aria-hidden": true) do
      tag.path(d: "M4 8h3l1.5-2h7L17 8h3a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z", "stroke-linecap": "round", "stroke-linejoin": "round") +
        tag.circle(cx: "12", cy: "13", r: "3.2")
    end
  end

  def profile_edit_chip(label = "Edit")
    tag.span(class: "inline-flex items-center gap-1 rounded-full bg-[#e7f8f3] px-2 py-0.5 text-xs font-semibold text-[#008069]") do
      profile_pencil_icon + tag.span(label)
    end
  end

  def profile_row(label, value, field, empty_prompt:)
    empty = value.blank?
    shown = empty ? empty_prompt : value
    tag.button type: "button",
      class: "flex w-full cursor-pointer items-center justify-between gap-3 rounded-xl bg-white px-4 py-3 text-left ring-1 ring-[#d5e3db] transition hover:bg-[#f4fbf7] hover:ring-[#008069] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#008069]",
      data: { action: "profile-editor#open", profile_editor_field_param: field },
      aria: { label: empty ? empty_prompt : "Edit #{label.downcase}" } do
      tag.span(class: "min-w-0") do
        tag.span(label, class: "block text-xs font-medium uppercase tracking-wide text-[#667781]") +
          tag.span(shown, class: "mt-1 block text-sm #{empty ? "font-medium text-[#008069]" : "text-[#111b21]"}")
      end + profile_edit_chip(empty ? "Add" : "Edit")
    end
  end

  def name_status_badge(profile)
    status = profile.new_name_status.presence || profile.name_status
    label, classes =
      case status.to_s.upcase
      when "APPROVED"
        [ "Approved", "bg-[#e5f6ec] text-[#0f7a3e]" ]
      when "PENDING", "PENDING_REVIEW"
        [ "Pending review", "bg-[#fff4d8] text-[#8a5a10]" ]
      when "DECLINED", "REJECTED"
        [ "Rejected", "bg-[#fde8e4] text-[#9f2d2d]" ]
      else
        [ status.present? ? status.to_s.humanize : "Not reviewed", "bg-[#eef2f0] text-[#4d5b54]" ]
      end
    tag.span(label, class: "inline-flex items-center rounded-full px-2.5 py-1 text-xs font-medium #{classes}")
  end

  def username_status_badge(profile)
    return if profile.username.blank? && profile.username_status.blank?

    label, classes =
      case profile.username_status.to_s
      when "approved"
        [ "Username approved", "bg-[#e5f6ec] text-[#0f7a3e]" ]
      when "reserved"
        [ "Username reserved", "bg-[#fff4d8] text-[#8a5a10]" ]
      when "deleted"
        [ "Username deleted", "bg-[#eef2f0] text-[#4d5b54]" ]
      else
        [ profile.username_status.to_s.humanize.presence || "Username", "bg-[#eef2f0] text-[#4d5b54]" ]
      end
    tag.span(label, class: "inline-flex items-center rounded-full px-2.5 py-1 text-xs font-medium #{classes}")
  end

  def oba_status_label(status)
    OBA_STATUS_LABELS[status.to_s.upcase].presence || status.to_s.humanize.presence || "Unknown"
  end

  def profile_dialog_title(field)
    DIALOG_TITLES[field.to_s].presence || "Edit profile"
  end
end
