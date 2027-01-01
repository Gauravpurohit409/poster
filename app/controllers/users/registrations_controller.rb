module Users
  class RegistrationsController < Devise::RegistrationsController
    before_action :configure_permitted_parameters

    protected

    def configure_permitted_parameters
      devise_parameter_sanitizer.permit(:sign_up, keys: %i[name company])
      devise_parameter_sanitizer.permit(:account_update, keys: %i[name company])
    end

    public

    skip_before_action :load_current_project, only: :destroy

    def destroy
      if resource.last_owner_of_any_project?
        redirect_to edit_user_registration_path, alert: "Delete the project or transfer ownership before deleting this login. A project with another owner stays."
        return
      end

      ads = Ads::ConnectorRemoval.call(user_id: resource.id)
      super
      warn_about_unpaused_ads(ads) if ads
    end
  end
end
