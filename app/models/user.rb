class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :confirmable, :lockable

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

  def release_or_remove_projects
    memberships.includes(:project).find_each do |membership|
      project = membership.project
      if membership.owner? && project.owners.count == 1
        project.destroy!
      elsif membership.owner?
        successor = project.owners.where.not(user_id: id).order(:id).first
        reassign_workspace_owner(project, successor.user_id) if successor
      end
    end
  end

  def reassign_workspace_owner(project, owner_id)
    %w[campaigns consents contact_lists contacts marketing_suppressions tags templates whatsapp_accounts].each do |table|
      project.public_send(table == "whatsapp_accounts" ? :whatsapp_account : table).then do |records|
        if records.respond_to?(:update_all)
          records.update_all(user_id: owner_id)
        elsif records
          records.update_columns(user_id: owner_id)
        end
      end
    end
  end
end
