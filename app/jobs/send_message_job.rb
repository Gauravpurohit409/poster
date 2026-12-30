class SendMessageJob < ApplicationJob
  queue_as :messages
  retry_on Meta::Client::RateLimitError, wait: :polynomially_longer, attempts: 5

  def perform(recipient_id)
    recipient = CampaignRecipient.find(recipient_id)
    return unless %w[pending queued].include?(recipient.status)

    campaign = recipient.campaign
    account = campaign.whatsapp_account
    if account&.restricted?
      recipient.mark_failed!(code: nil, message: "This WhatsApp account is restricted")
      return
    end

    template = campaign.template_for(recipient)
    if Contacts::Sendable.excluded?(project: campaign.project, phone_number: recipient.phone_number)
      contact = Contact.find_by(project: campaign.project, phone_number: recipient.phone_number)
      if contact&.blocked?
        recipient.mark_failed!(code: "blocked", message: "This person is blocked and cannot receive messages")
      else
        recipient.mark_failed!(code: "opted_out", message: "This person opted out and cannot receive messages")
      end
      return
    end

    media = campaign.media_payload if template.media_type?
    if template.media_type? && media.nil?
      recipient.mark_failed!(code: "media_missing", message: "This campaign has no media for its #{template.header_format.downcase} header")
      return
    end

    result = Meta::Client.new(account).send_template_message(
      to: recipient.phone_number,
      template: template,
      parameters: campaign.parameters_for(recipient),
      media: media
    )
    recipient.mark_sent!(result.dig("messages", 0, "id"))
    SimulateDeliveryJob.set(wait: 2.seconds).perform_later(recipient.id) if account&.demo_mode?
  rescue Meta::Client::RateLimitError
    raise
  rescue PublicMediaUrl::MissingHost => error
    recipient.mark_failed!(code: "media_host_missing", message: error.message)
  rescue Meta::Client::Error => error
    if error.code.to_s == "190"
      recipient.campaign.whatsapp_account.update!(reconnect_required: true)
    end
    recipient.mark_failed!(code: error.code, message: error.message)
  end
end
