class Campaign < ApplicationRecord
  STATUSES = %w[draft scheduled running completed failed paused stopped].freeze
  # North America per-delivered-message rates from the October 2026 R&D note.
  DELIVERY_RATES = {
    "MARKETING" => BigDecimal("0.02875"),
    "UTILITY" => BigDecimal("0.00391"),
    "AUTHENTICATION" => BigDecimal("0.00391")
  }.freeze

  AUDIENCE_SOURCES = %w[contacts paste csv].freeze

  include MediaSource

  attr_accessor :allow_incomplete_draft

  include ProjectScoped
  belongs_to :template
  belongs_to :variant_template, class_name: "Template", optional: true
  has_many :recipients, class_name: "CampaignRecipient", dependent: :destroy

  media_source :media,
    url: :media_url,
    format: -> { template&.header_format },
    required: -> { template&.media_type? && (new_record? || draft?) && !allow_incomplete_draft }

  validates :name, presence: true, length: { maximum: 120 }
  validates :status, inclusion: { in: STATUSES }
  validates :audience_source, inclusion: { in: AUDIENCE_SOURCES }
  validate :template_belongs_to_user
  validate :variant_template_matches

  def draft?
    status == "draft"
  end

  def scheduled?
    status == "scheduled"
  end

  def running?
    status == "running"
  end

  def paused?
    status == "paused"
  end

  def stopped?
    status == "stopped"
  end

  def replies_count
    self[:replies_count].to_i
  rescue ActiveModel::MissingAttributeError
    0
  end

  def media_required?
    template&.media_type? || false
  end

  def media_payload
    link = media_link
    { link: link, filename: media_filename } if link.present?
  end

  def parameters_for(recipient)
    default_parameters.to_h.stringify_keys.merge(recipient.parameters.to_h.stringify_keys.compact_blank)
  end

  # Recipients still waiting to be handed to WhatsApp. Delivery and read
  # receipts arrive after this, so they are not part of the queue.
  def dispatched_count
    total_recipients - recipients.where(status: %w[pending queued]).count
  end

  def estimated_delivery_cost
    DELIVERY_RATES.fetch(template.category, BigDecimal("0")) * delivered_count
  end

  def estimated_send_cost(recipient_count = total_recipients)
    return BigDecimal("0") if template.blank?

    DELIVERY_RATES.fetch(template.category, BigDecimal("0")) * recipient_count.to_i
  end

  def editable?
    draft? || scheduled?
  end

  def high_failure_rate?
    total_recipients >= 5 && failed_count * 5 >= total_recipients
  end

  def template_for(recipient)
    recipient.variant == "b" && variant_template ? variant_template : template
  end

  def assign_variants!
    if variant_template_id.blank?
      recipients.update_all(variant: nil)
      return
    end

    recipients.order(:id).each_with_index do |recipient, index|
      recipient.update_column(:variant, index.even? ? "a" : "b")
    end
  end

  def refresh_completion!
    reload
    broadcast_progress
    return unless running?
    return if recipients.where(status: %w[pending queued]).exists?

    update!(status: "completed", completed_at: Time.current)
    broadcast_progress
  end

  def broadcast_progress
    broadcast_replace_to self, target: "campaign_stats", partial: "campaigns/stats", locals: { campaign: self }
  rescue StandardError => error
    Rails.logger.warn("Campaign broadcast skipped: #{error.class}: #{error.message}")
  end

  def whatsapp_account
    project&.whatsapp_account
  end

  private

  def variant_template_matches
    return if variant_template.blank?

    errors.add(:variant_template, "must be one of your templates") if project_id.present? && variant_template.project_id != project_id
    errors.add(:variant_template, "must be a different template") if variant_template_id == template_id
    return if template.blank?

    errors.add(:variant_template, "must be the same type as version A") if variant_template.category != template.category
    if variant_template.template_type != template.template_type
      errors.add(:variant_template, "must use the same message format as version A (#{template.type_label.downcase})")
    end
    if variant_template.required_parameter_keys != template.required_parameter_keys
      errors.add(:variant_template, "must use the same variables as version A")
    end
  end

  def template_belongs_to_user
    return if template.blank? || project_id.blank?
    return if template.project_id == project_id

    errors.add(:template, "must be one of your templates")
  end
end
