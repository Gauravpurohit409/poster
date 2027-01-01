class AdsConnectionsController < ApplicationController
  include AdsWorkspace

  rescue_from Ads::Connector::Failure do |error|
    redirect_to ads_connection_path, alert: error.message
  end

  def show
    @connection = current_project.ads_connection
    @demo_workspace = Ads::Access.demo_mode?(current_project)
    @live_block_reason = Ads::Access.live_block_reason(current_project)
    @spending_ads = current_project.ads.may_be_spending.to_a
  end

  def create
    return redirect_to ads_connection_path, alert: "Accept Meta's advertising terms to connect ads." unless params[:accept_terms] == "1"

    if params[:demo].present?
      connector.connect_demo
      redirect_to ads_path, notice: "Demo ad account connected. Nothing is sent to Meta."
    else
      record = connector.start_live(
        code: params[:code],
        ad_account_ids: params[:ad_account_ids],
        page_ids: params[:page_ids],
        phone_number_id: params[:phone_number_id]
      )
      if record.choosing_assets?
        redirect_to ads_connection_path, notice: "Choose the ad account and Page to use."
      else
        redirect_to ads_path, notice: "Ads connected."
      end
    end
  end

  def update
    connector.finalize(ad_account_id: params[:ad_account_id], page_id: params[:page_id])
    redirect_to ads_path, notice: "Ads connected."
  end

  def check
    connector.refresh
    redirect_to ads_connection_path, notice: "Ad account checked."
  end

  def destroy
    force = params[:force] == "1"
    result = connector.disconnect(force: force)
    if result.failed.empty?
      redirect_to ads_connection_path, notice: "Ads disconnected. The saved Meta token was deleted."
    else
      flash[:alert] = result.failure_message
      flash[:ads_manager_url] = result.ads_manager_url
      redirect_to ads_connection_path(blocked: (1 unless force))
    end
  end

  private

  def connector
    Ads::Connector.new(project: current_project, user: current_user)
  end
end
