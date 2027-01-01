class ProjectsController < ApplicationController
  def index
    @memberships = current_user.memberships.includes(project: :whatsapp_account).order(:id)
    project_ids = @memberships.map(&:project_id)
    @contact_counts = Contact.where(project_id: project_ids).group(:project_id).count
    @campaign_counts = Campaign.where(project_id: project_ids).group(:project_id).count
    @reply_counts = InboundMessage.joins(:whatsapp_account).where(whatsapp_accounts: { project_id: project_ids }).group("whatsapp_accounts.project_id").count
  end

  def create
    project = Project.create!(name: project_name)
    current_user.memberships.create!(project: project, role: "owner")
    project.ensure_defaults!
    session[:project_id] = project.id
    redirect_to dashboard_path, notice: "Project created. This project starts in demo mode."
  end

  def switch
    membership = current_user.memberships.find_by(project_id: params[:id])
    if membership.nil?
      redirect_to dashboard_path, alert: "You do not belong to that project."
      return
    end

    session[:project_id] = membership.project_id
    redirect_to(membership.agent? ? inbox_path : dashboard_path)
  end

  def destroy
    require_owner!
    return if performed?

    project = current_project
    ads = Ads::PauseAll.call(project)
    if ads.failed.any? && params[:delete_anyway] != "1"
      warn_about_unpaused_ads(ads)
      return redirect_to manage_path(ads_still_running: 1)
    end

    project.disconnect_from_meta
    project.destroy!
    session.delete(:project_id)
    redirect_to dashboard_path, notice: "Project deleted."
    warn_about_unpaused_ads(ads)
  end

  private

  def project_name
    params[:name].to_s.strip.presence || params.dig(:project, :name).to_s.strip.presence || "New project"
  end
end
