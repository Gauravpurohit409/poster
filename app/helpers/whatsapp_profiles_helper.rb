module WhatsappProfilesHelper
  def profile_row(label, value, field)
    tag.button type: "button",
      class: "flex w-full items-start justify-between gap-3 rounded-xl bg-white px-4 py-3 text-left focus:outline-none focus-visible:ring-2 focus-visible:ring-[#008069]",
      data: { action: "profile-editor#open", profile_editor_field_param: field },
      aria: { label: "Edit #{label.downcase}" } do
      tag.span do
        tag.span(label, class: "block text-xs font-medium uppercase tracking-wide text-[#667781]") +
          tag.span(value, class: "mt-1 block text-sm text-[#111b21]")
      end + tag.span("Edit", class: "shrink-0 text-xs font-semibold text-[#008069]")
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
        [ status.presence || "Not reviewed", "bg-[#eef2f0] text-[#4d5b54]" ]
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
end
