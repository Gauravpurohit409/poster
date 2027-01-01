module AdsHelper
  def ad_status_pill(ad)
    palette = case ad.status_label
    when "Active" then "bg-[#e5f6ec] text-[#0f7a3e]"
    when "In review", "Processing", "Setting up", "Publishing", "Approved, waiting" then "bg-[#e7eef8] text-[#1e3a5f]"
    when "Rejected", "Has issues", "Billing problem", "Setup failed", "Setup interrupted", "Publish not confirmed" then "bg-[#fde8e4] text-[#9f2d2d]"
    when "Paused", "Paused in Ads Manager" then "bg-[#fff4d8] text-[#8a5a10]"
    else "bg-[#eef2f0] text-[#4d5b54]"
    end
    tag.span(ad.status_label, class: "inline-flex items-center whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-medium #{palette}")
  end
end
