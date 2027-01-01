module Campaigns
  class Results
    FUNNELS = RecipientQuery::FUNNELS
    ERROR_EXPLANATIONS = {
      "131026" => "The number could not receive the message. It may be invalid, not on WhatsApp, or blocked.",
      "131047" => "More than 24 hours have passed since the customer last messaged, so only a template can be sent.",
      "131051" => "WhatsApp does not support this message type.",
      "131053" => "WhatsApp could not download the media file.",
      "130472" => "This number is part of a Meta experiment and did not receive the message.",
      "132000" => "The number of template variables did not match the approved template.",
      "132001" => "The template does not exist or is not approved in this language.",
      "133010" => "The sending phone number is not registered with WhatsApp.",
      "190" => "The WhatsApp access token expired. Reconnect the account and try again.",
      "opted_out" => "This person opted out and cannot receive messages.",
      "blocked" => "This person is blocked and cannot receive messages.",
      "media_missing" => "The campaign had no media file for the template header.",
      "media_host_missing" => "Poster could not build a public link for the uploaded media."
    }.freeze

    attr_reader :campaign

    def initialize(campaign)
      @campaign = campaign
    end

    def audience_count
      @audience_count ||= [ campaign.total_recipients, campaign.recipients.count ].max
    end

    def funnel_tabs
      FUNNELS.map do |key|
        count = count_for(key)
        {
          key: key,
          label: key == "overview" ? "Overview" : key.humanize,
          count: count,
          percent: percent(count, audience_count)
        }
      end
    end

    def count_for(key)
      case key
      when "overview" then audience_count
      when "sent" then sent_count
      when "delivered" then delivered_count
      when "read" then read_count
      when "replied" then replied_count
      when "failed" then failed_count
      else 0
      end
    end

    def sent_count
      @sent_count ||= campaign.recipients.where("sent_at IS NOT NULL OR status IN (?)", %w[sent delivered read]).count
    end

    def delivered_count
      @delivered_count ||= campaign.recipients.where("delivered_at IS NOT NULL OR status IN (?)", %w[delivered read]).count
    end

    def read_count
      @read_count ||= campaign.recipients.where("read_at IS NOT NULL OR status = ?", "read").count
    end

    def failed_count
      @failed_count ||= campaign.recipients.where(status: "failed").count
    end

    def replied_count
      self.class.replied_phones(campaign).size
    end

    def self.replied_phones(campaign)
      account = campaign.user.whatsapp_account
      return [] if account.nil?

      phones = campaign.recipients.distinct.pluck(:phone_number)
      return [] if phones.empty?

      scope = InboundMessage.where(whatsapp_account_id: account.id, from_number: phones)
      scope = scope.where("received_at >= ?", campaign.started_at) if campaign.started_at.present?
      scope.distinct.pluck(:from_number)
    end

    def duration_label
      start_at = campaign.started_at
      end_at = campaign.completed_at
      return "—" if start_at.blank?
      return "In progress" if end_at.blank?

      seconds = [ (end_at - start_at).to_i, 0 ].max
      return "#{seconds}s" if seconds < 60

      minutes, rest = seconds.divmod(60)
      return "#{minutes}m #{rest}s" if minutes < 60

      hours, minutes = minutes.divmod(60)
      "#{hours}h #{minutes}m"
    end

    def daily_series
      dates = Hash.new { |hash, key| hash[key] = { enqueued: 0, sent: 0, delivered: 0, read: 0, failed: 0 } }

      campaign.recipients.find_each do |recipient|
        enqueue_on = (recipient.created_at || campaign.created_at)&.in_time_zone&.to_date
        dates[enqueue_on][:enqueued] += 1 if enqueue_on
        dates[recipient.sent_at.in_time_zone.to_date][:sent] += 1 if recipient.sent_at
        dates[recipient.delivered_at.in_time_zone.to_date][:delivered] += 1 if recipient.delivered_at
        dates[recipient.read_at.in_time_zone.to_date][:read] += 1 if recipient.read_at
        if recipient.failed?
          failed_on = (recipient.updated_at || recipient.created_at)&.in_time_zone&.to_date
          dates[failed_on][:failed] += 1 if failed_on
        end
      end

      dates.keys.compact.sort.map { |date| [ date, dates[date] ] }
    end

    def failure_groups
      campaign.recipients.where(status: "failed").group(:error_code).count.map do |code, count|
        key = code.to_s.presence
        {
          code: key.presence || "unknown",
          count: count,
          explanation: explanation_for(key)
        }
      end.sort_by { |row| -row[:count] }
    end

    def explanation_for(code)
      ERROR_EXPLANATIONS[code.to_s] || "WhatsApp could not deliver this message."
    end

    def preview_values(recipient = nil)
      values = campaign.default_parameters.to_h.stringify_keys
      sample = recipient || campaign.recipients.order(:id).first
      values = campaign.parameters_for(sample) if sample
      values.presence || campaign.template.example_values.to_h.stringify_keys
    end

    private

    def percent(count, total)
      return 0 if total.to_i <= 0

      ((count * 100.0) / total).round
    end
  end
end
