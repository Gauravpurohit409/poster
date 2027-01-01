class Membership < ApplicationRecord
  ROLES = %w[owner manager agent].freeze

  belongs_to :user
  belongs_to :project

  validates :role, inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :project_id }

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
    owner? || manager?
  end
end
