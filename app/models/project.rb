class Project < ApplicationRecord
  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :invites, class_name: "ProjectInvite", dependent: :destroy
  has_one :whatsapp_account, dependent: :destroy
  has_one :opt_setting, dependent: :destroy
  has_many :campaigns, dependent: :destroy
  has_many :templates, dependent: :destroy
  has_many :consents, dependent: :destroy
  has_many :contacts, dependent: :destroy
  has_many :tags, dependent: :destroy
  has_many :contact_lists, dependent: :destroy
  has_many :marketing_suppressions, dependent: :destroy
  has_many :contact_attribute_definitions, dependent: :destroy
  has_many :outbound_messages, dependent: :destroy

  validates :name, presence: true, length: { maximum: 120 }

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

  def disconnect_from_meta
    account = whatsapp_account
    return if account.nil? || account.demo_mode? || account.access_token.blank?

    Meta::EmbeddedSignup.disconnect(account)
  rescue StandardError => error
    Rails.logger.warn("Meta disconnect skipped during project deletion: #{error.class}")
  end
end
