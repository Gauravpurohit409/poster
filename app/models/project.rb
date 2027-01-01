class Project < ApplicationRecord
  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :invites, class_name: "ProjectInvite", dependent: :destroy
  has_one :whatsapp_account, dependent: :destroy
  has_one :opt_setting, dependent: :destroy
  has_many :campaigns, dependent: :destroy
  has_many :templates, dependent: :destroy
  has_many :consents, dependent: :destroy
  has_many :ad_referrals, dependent: :delete_all
  has_many :contacts, dependent: :destroy
  has_many :tags, dependent: :destroy
  has_many :contact_lists, dependent: :destroy
  has_many :marketing_suppressions, dependent: :destroy
  has_many :contact_attribute_definitions, dependent: :destroy
  has_many :outbound_messages, dependent: :destroy
  has_one :ads_connection, dependent: :destroy
  has_many :ads, dependent: :destroy

  # Runs before the ads connection and its token are destroyed.
  before_destroy :pause_ads_before_removal, prepend: true

  validates :name, presence: true, length: { maximum: 120 }

  WORKSPACE_OWNER_TABLES = %w[campaigns consents contact_lists contacts marketing_suppressions tags templates whatsapp_accounts].freeze

  def self.resolve_scope(user: nil, project: nil)
    return project if project.present?
    return if user.nil?

    memberships = user.memberships.limit(2).to_a
    if memberships.size > 1
      raise ArgumentError, "project is required when the user belongs to more than one project"
    end

    memberships.first&.project
  end

  def owner
    owners.order(:id).first&.user
  end

  def owner_id
    owners.order(:id).first&.user_id
  end

  def owners
    memberships.where(role: "owner")
  end

  def inbound_messages
    whatsapp_account&.inbound_messages || InboundMessage.none
  end

  def ensure_defaults!
    create_whatsapp_account!(demo_mode: true, user: owner) unless whatsapp_account
    OptSetting.ensure_for!(self)
    self
  end

  def workspace_owned_by?(user_id)
    return false if user_id.blank?

    WORKSPACE_OWNER_TABLES.any? do |table|
      records = table == "whatsapp_accounts" ? whatsapp_account : public_send(table)
      if records.respond_to?(:where)
        records.where(user_id: user_id).exists?
      else
        records&.user_id == user_id
      end
    end
  end

  def reassign_workspace_owner!(owner_id)
    return if owner_id.blank?

    WORKSPACE_OWNER_TABLES.each do |table|
      records = table == "whatsapp_accounts" ? whatsapp_account : public_send(table)
      if records.respond_to?(:update_all)
        records.update_all(user_id: owner_id)
      elsif records
        records.update_columns(user_id: owner_id)
      end
    end
  end

  def disconnect_from_meta
    account = whatsapp_account
    return if account.nil? || account.demo_mode? || account.access_token.blank?

    Meta::EmbeddedSignup.disconnect(account)
  rescue StandardError => error
    Rails.logger.warn("Meta disconnect skipped during project deletion: #{error.class}")
  end

  private

  def pause_ads_before_removal
    Ads::PauseAll.call(self).failed.each do |ad|
      Rails.logger.error("Ad #{ad.id} could not be paused before project #{id} was removed. Campaign #{ad.meta_campaign_id} may still be spending.")
    end
  rescue StandardError => error
    Rails.logger.error("Ads could not be paused before project #{id} was removed: #{error.class}")
  end
end
