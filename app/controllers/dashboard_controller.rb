class DashboardController < ApplicationController
  before_action :require_manager!

  def show
    @account = current_project.whatsapp_account
    @templates = current_project.templates
    @campaigns = current_project.campaigns.includes(:template).order(updated_at: :desc).limit(6)
  end
end
