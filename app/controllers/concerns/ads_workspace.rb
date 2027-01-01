module AdsWorkspace
  extend ActiveSupport::Concern

  included do
    before_action :require_manager!
    before_action :require_ads_visible!
  end

  private

  # Live workspaces see nothing about ads until the operator has set them up.
  def require_ads_visible!
    return if Ads::Access.visible?(current_project)

    redirect_to dashboard_path, alert: "Ads are not available for this workspace yet."
  end
end
