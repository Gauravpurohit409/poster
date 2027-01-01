class CampaignSenderJob < ApplicationJob
  queue_as :campaigns

  def perform(campaign_id)
    campaign = Campaign.find(campaign_id)
    recipient_ids = []
    gap = 0.02

    campaign.with_lock do
      return unless %w[running scheduled].include?(campaign.status)

      if campaign.scheduled? && campaign.scheduled_at.present? && campaign.scheduled_at.future?
        CampaignSenderJob.set(wait_until: campaign.scheduled_at).perform_later(campaign.id)
        return
      end

      unless campaign.template.approved? && (campaign.variant_template.nil? || campaign.variant_template.approved?)
        campaign.update!(
          status: "failed",
          failure_reason: "The template was no longer approved when the send started.",
          completed_at: Time.current
        )
        campaign.broadcast_progress
        return
      end

      campaign.update!(status: "running", started_at: campaign.started_at || Time.current)
      account = campaign.whatsapp_account
      gap = account&.demo_mode? ? 0.15 : 0.02

      campaign.recipients.where(status: "pending").find_each do |recipient|
        if Contacts::Sendable.excluded?(project: campaign.project, phone_number: recipient.phone_number)
          contact = Contact.find_by(project: campaign.project, phone_number: recipient.phone_number)
          if contact&.blocked?
            recipient.mark_failed!(code: "blocked", message: "This person is blocked and cannot receive messages")
          else
            recipient.mark_failed!(code: "opted_out", message: "This person opted out and cannot receive messages")
          end
          next
        end

        recipient.mark_queued!
        recipient_ids << recipient.id
      end
    end

    recipient_ids.each_with_index do |recipient_id, index|
      SendMessageJob.set(wait: index * gap).perform_later(recipient_id)
    end

    campaign.refresh_completion! if campaign.recipients.where(status: %w[pending queued]).none?
  end
end
