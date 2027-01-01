class User < ApplicationRecord
  # Seeded with a published password, so anyone can be this user.
  PUBLIC_DEMO_EMAIL = "demo@marquee.test".freeze

  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :confirmable, :lockable

  # Runs first: it needs to know which ads connections this user made.
  before_destroy :release_ads_connections
  before_destroy :reassign_sender_and_invites
  before_destroy :disconnect_owned_projects
  before_destroy :release_or_remove_projects

  has_many :memberships, dependent: :destroy
  has_many :projects, through: :memberships
  has_many :campaigns
  has_many :templates
  has_many :consents
  has_many :contacts
  has_many :tags
  has_many :contact_lists
  has_many :marketing_suppressions

  validates :name, presence: true, length: { maximum: 80 }
  validates :company, length: { maximum: 120 }, allow_blank: true

  # Temporary: do not send Devise confirmation_instructions after signup.
  # Production currently has no SMTP, so that mail raises and 500s the request.
  before_create :skip_confirmation_notification!

  after_create :provision_primary_project

  def whatsapp_account
    primary_project&.whatsapp_account
  end

  def inbound_messages
    whatsapp_account&.inbound_messages || InboundMessage.none
  end

  def primary_project
    memberships.includes(:project).order(:id).first&.project
  end

  def membership_for(project)
    return if project.nil?

    memberships.find_by(project_id: project.id)
  end

  def last_owner_projects
    memberships.where(role: "owner").includes(:project).filter_map do |membership|
      membership.project if membership.project.owners.count == 1
    end
  end

  def last_owner_of_any_project?
    last_owner_projects.any?
  end

  private

  def provision_primary_project
    return if memberships.exists?

    project = Project.create!(name: company.presence || name)
    memberships.create!(project: project, role: "owner")
    project.ensure_defaults!
  end

  def disconnect_owned_projects
    last_owner_projects.each do |project|
      account = project.whatsapp_account
      next if account.nil? || account.demo_mode? || account.access_token.blank?

      Meta::EmbeddedSignup.disconnect(account)
    rescue StandardError => error
      Rails.logger.warn("Meta disconnect skipped during account deletion: #{error.class}")
    end
  end

  def release_ads_connections
    Ads::ConnectorRemoval.call(user_id: id)
  end

  def reassign_sender_and_invites
    OutboundMessage.where(user_id: id).update_all(user_id: nil)
    Ad.where(user_id: id).update_all(user_id: nil)
    AdsConnection.where(connected_by_id: id).update_all(connected_by_id: nil)
    AdsConnection.where(terms_accepted_by_id: id).update_all(terms_accepted_by_id: nil)
    ProjectInvite.where(invited_by_id: id).find_each do |invite|
      successor_id = invite.project.owners.where.not(user_id: id).order(:id).pick(:user_id)
      if successor_id
        invite.update_columns(invited_by_id: successor_id)
      else
        invite.destroy!
      end
    end
  end

  def release_or_remove_projects
    memberships.includes(:project).find_each do |membership|
      project = membership.project
      if membership.owner? && project.owners.count == 1
        project.destroy!
      else
        successor_id = project.owners.where.not(user_id: id).order(:id).pick(:user_id)
        project.reassign_workspace_owner!(successor_id) if successor_id && project.workspace_owned_by?(id)
      end
    end
    reassign_orphaned_workspace_rows
  end

  def reassign_orphaned_workspace_rows
    project_ids = []
    [ Campaign, Consent, ContactList, Contact, MarketingSuppression, Tag, Template, WhatsappAccount ].each do |model|
      project_ids.concat(model.where(user_id: id).distinct.pluck(:project_id))
    end

    Project.where(id: project_ids.uniq).find_each do |project|
      successor_id = project.owner_id
      next if successor_id.blank? || successor_id == id

      project.reassign_workspace_owner!(successor_id)
    end
  end
end
