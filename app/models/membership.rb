class Membership < ApplicationRecord
  ROLES = %w[owner manager agent].freeze
  MANAGING_ROLES = %w[owner manager].freeze

  belongs_to :user
  belongs_to :project

  validates :role, inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :project_id }

  # What happened to the ads this member had connected, when a change released them.
  attr_reader :released_ads

  # Deleting a whole project pauses its ads itself.
  after_destroy :release_ads_connection, unless: -> { destroyed_by_association&.active_record == Project }
  after_update :release_ads_connection, if: -> { saved_change_to_role? && !manages_workspace? }

  def owner?
    role == "owner"
  end

  def manager?
    role == "manager"
  end

  def agent?
    role == "agent"
  end

  def manages_workspace?
    MANAGING_ROLES.include?(role)
  end

  private

  def release_ads_connection
    @released_ads = Ads::ConnectorRemoval.call(user_id: user_id, project_id: project_id)
  end
end
