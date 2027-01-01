class AdsConnection < ApplicationRecord
  STATUSES = %w[pending_assets connected reconnect_required].freeze
  EXPIRY_WARNING = 7.days
  DELIVERABLE_ACCOUNT_STATUSES = [ 1, 9 ].freeze
  ACCOUNT_STATUS_LABELS = {
    1 => "active", 2 => "disabled", 3 => "unsettled", 7 => "pending risk review", 8 => "pending settlement",
    9 => "in grace period", 100 => "pending closure", 101 => "closed"
  }.freeze

  belongs_to :project
  belongs_to :connected_by, class_name: "User", optional: true
  belongs_to :terms_accepted_by, class_name: "User", optional: true

  encrypts :access_token
  encrypts :pending_access_token

  validates :status, inclusion: { in: STATUSES }
  validates :project_id, uniqueness: true

  def connected?
    status != "pending_assets" && ad_account_id.present? && page_id.present?
  end

  def choosing_assets?
    pending_access_token.present?
  end

  def token_expired?
    token_expires_at.present? && token_expires_at <= Time.current
  end

  def token_expiring_soon?
    token_expires_at.present? && !token_expired? && token_expires_at <= EXPIRY_WARNING.from_now
  end

  def needs_reconnect?
    status == "reconnect_required" || token_expired?
  end

  def usable?
    connected? && !needs_reconnect? && (demo? || access_token.present?)
  end

  def reconnect_required!
    update!(status: "reconnect_required") if status == "connected"
  end

  def note_error!(error)
    reconnect_required! if error.respond_to?(:token_problem?) && error.token_problem?
  end

  def throttled?
    throttled_until.present? && throttled_until.future?
  end

  def account_status_label
    ACCOUNT_STATUS_LABELS.fetch(account_status, "unknown")
  end

  # What stops this ad account from running an ad, in the words the client needs.
  def readiness_issues
    issues = []
    issues << "Reconnect ads: Meta no longer accepts the saved access." if needs_reconnect?
    unless DELIVERABLE_ACCOUNT_STATUSES.include?(account_status)
      issues << "Meta reports this ad account as #{account_status_label}. Fix it in Ads Manager, then check again."
    end
    issues << "Add a payment method to the ad account in Ads Manager. Without one Meta accepts the ad but never delivers it." unless payment_method?
    issues << "#{currency.presence || "This currency"} is not a currency Poster can set a budget in." unless Ads::Money.supported?(currency)
    issues
  end

  def ads_manager_url
    Ads::Links.ads_manager(ad_account_id)
  end
end
