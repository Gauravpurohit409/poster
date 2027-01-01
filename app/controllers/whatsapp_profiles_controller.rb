class WhatsappProfilesController < ApplicationController
  before_action :require_manager!
  before_action :load_account

  def show
    result = Profiles::Sync.call(@account)
    @profile = result.profile
    @notices = result.notices
    @status_message = flash[:profile_status]
    @status_kind = flash[:profile_kind]
  end

  def update
    result = Profiles::Updater.update_field(@account, params[:field], field_value)
    respond_with_result(result)
  end

  def picture
    result = Profiles::Updater.update_picture(@account, params[:profile_picture])
    respond_with_result(result)
  end

  def display_name
    result = Profiles::Updater.update_display_name(@account, params[:display_name])
    respond_with_result(result)
  end

  def username
    result = Profiles::Updater.update_username(@account, params[:username], force_transfer: params[:force_transfer].to_s == "1")
    respond_with_result(result)
  end

  def destroy_username
    result = Profiles::Updater.delete_username(@account)
    respond_with_result(result)
  end

  def official_business_account
    result = Profiles::Updater.apply_oba(@account, oba_params)
    respond_with_result(result)
  end

  private

  def load_account
    @account = current_project.whatsapp_account
  end

  def field_value
    params[:field].to_s == "websites" ? Array(params[:websites]) : params[:value]
  end

  def oba_params
    params.permit(
      :business_website_url, :primary_country_of_operation, :primary_language,
      :parent_business_or_brand, :additional_supporting_information, supporting_links: []
    )
  end

  def respond_with_result(result)
    @profile = result.profile
    @notices = []
    @status_message = result.message
    @status_kind = result.ok? ? "success" : "error"
    @transfer_required = result.transfer_required
    @pending_username = params[:username]

    respond_to do |format|
      format.turbo_stream { render :update, status: result.ok? ? :ok : :unprocessable_entity }
      format.html do
        if result.ok?
          redirect_to whatsapp_profile_path, notice: result.message
        else
          render :show, status: :unprocessable_entity
        end
      end
    end
  end
end
