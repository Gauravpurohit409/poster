module ProjectScoped
  extend ActiveSupport::Concern

  included do
    belongs_to :project
    belongs_to :user

    before_validation :assign_project_and_owner
  end

  private

  def assign_project_and_owner
    self.project ||= user&.primary_project
    self.user ||= project&.owner
  end
end
