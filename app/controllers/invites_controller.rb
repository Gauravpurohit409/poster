class InvitesController < ApplicationController
  before_action :load_invite, only: %i[show accept]

  def show
    if @invite.accepted_at.present?
      redirect_to dashboard_path, alert: "That invite has already been used."
      return
    end

    unless current_user.email.casecmp?(@invite.email)
      sign_out current_user
      redirect_to new_user_session_path, alert: "Sign in as #{@invite.email} to accept this invite."
    end
  end

  def accept
    if @invite.accepted_at.present?
      redirect_to dashboard_path, alert: "That invite has already been used."
      return
    end

    membership = @invite.accept!(current_user)
    session[:project_id] = membership.project_id
    redirect_to(membership.agent? ? inbox_path : dashboard_path, notice: "You joined #{membership.project.name}.")
  rescue ActiveRecord::RecordInvalid
    redirect_to invite_path(@invite.token), alert: "This invite is for #{@invite.email}."
  end

  private

  def load_invite
    @invite = ProjectInvite.find_by!(token: params[:token])
  end
end
