class ApplicationController < ActionController::Base
  before_action :authenticate_user!, unless: :devise_controller?
  before_action :load_current_project, if: :user_signed_in?
  helper_method :current_project, :current_membership, :manager?, :owner?, :agent?

  def after_sign_in_path_for(resource)
    return projects_path if resource.memberships.limit(2).count > 1

    membership = resource.memberships.order(:id).first
    membership&.agent? ? inbox_path : dashboard_path
  end

  def after_sign_up_path_for(_resource)
    dashboard_path
  end

  private

  def load_current_project
    @current_membership = current_user.memberships.includes(:project).find_by(project_id: session[:project_id])
    @current_membership ||= current_user.memberships.includes(:project).order(:id).first
    if @current_membership.nil?
      project = Project.create!(name: current_user.company.presence || current_user.name)
      @current_membership = current_user.memberships.create!(project: project, role: "owner")
      project.ensure_defaults!
    end
    session[:project_id] = @current_membership.project_id
    @current_project = @current_membership.project
    @current_project.ensure_defaults! if @current_project.whatsapp_account.nil? || @current_project.opt_setting.nil?
  end

  def current_project
    @current_project
  end

  def current_membership
    @current_membership
  end

  def owner?
    current_membership&.owner?
  end

  def manager?
    current_membership&.manages_workspace?
  end

  def agent?
    current_membership&.agent?
  end

  def require_manager!
    return if manager?

    refuse_role
  end

  def require_owner!
    return if owner?

    refuse_role
  end

  def require_member!
    return if current_membership

    refuse_role
  end

  def refuse_role
    redirect_to(agent? ? inbox_path : dashboard_path, alert: "You do not have access to that page on this project.")
  end

  def warn_about_unpaused_ads(result)
    return if result.failed.empty?

    flash[:alert] = [ flash[:alert], result.failure_message ].compact_blank.join(" ")
    flash[:ads_manager_url] = result.ads_manager_url
  end
end
