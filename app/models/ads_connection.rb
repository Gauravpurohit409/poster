class AdsConnection < ApplicationRecord
  STATUSES = %w[pending_assets connected reconnect_required].freeze
  CONNECTOR_GONE = "Reconnect ads: the person who connected them no longer manages this project.".freeze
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

  # The member whose Facebook login this is no longer manages the project.
  # Publishing's last step and everything that takes the connection away hold
  # this row lock, so neither can slip between the other's check and write.
  def self.locked_for(project)
    transaction { yield lock.find_by(project_id: project.id) }
  end

  def connector_gone?
    connected_by_id.nil? || !project.memberships.where(user_id: connected_by_id, role: Membership::MANAGING_ROLES).exists?
  end

  # Removes every saved token. The chosen account stays, so past ads keep their context.
  def forget_token!
    return destroy! if ad_account_id.blank?

    update!(status: "reconnect_required", access_token: nil, token_expires_at: nil, pending_access_token: nil, pending: {})
  end

  def drop_pending_signup!
    return destroy! if ad_account_id.blank?

    update!(pending_access_token: nil, pending: {})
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
    if connector_gone?
      issues << CONNECTOR_GONE
    elsif needs_reconnect?
      issues << "Reconnect ads: Meta no longer accepts the saved access."
    end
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
