class AdsController < ApplicationController
  include AdsWorkspace

  FORM_FIELDS = %i[
    name headline primary_text greeting prefilled_message special_ad_category country city_key city_name radius_km
    age_min age_max gender daily_budget_input end_date dsa_payor dsa_beneficiary image
  ].freeze
  PREVIEW_FORMATS = { "Facebook feed" => "MOBILE_FEED_STANDARD", "Instagram feed" => "INSTAGRAM_STANDARD" }.freeze

  before_action :set_ad, only: %i[show destroy publish pause resume refresh]
  before_action :require_connection!, only: %i[new create cities]

  def index
    @connection = current_project.ads_connection
    @ads = current_project.ads.recent.with_attached_image.to_a
  end

  def new
    @ad = build_ad(
      special_ad_category: "NONE", country: "IN", radius_km: Ads::TargetingRules::SPECIAL_CATEGORY_MIN_RADIUS_KM,
      age_min: 18, age_max: 65, gender: "all",
      end_date: Time.current.in_time_zone(@connection.timezone_name).to_date + 7,
      dsa_payor: @connection.dsa_payor, dsa_beneficiary: @connection.dsa_beneficiary,
      greeting: "Hi! Thanks for your interest. How can we help?",
      prefilled_message: "Hi, I saw your ad and would like to know more."
    )
  end

  def create
    upload = params.dig(:ad, :image)
    @ad = build_ad(params.require(:ad).permit(*FORM_FIELDS).to_h)
    bytes = nil
    if upload.respond_to?(:read)
      bytes = upload.read
      upload.rewind
    end

    if Ads::Creator.new(@ad).submit(bytes)
      redirect_to ad_path(@ad), notice: "Setting up your ad. It will not spend anything until you publish it."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def show
    @connection = current_project.ads_connection
    @manageable = @ad.manageable_with?(@connection)
    load_preview
    @run_block_reason = Ads::Access.run_block_reason(current_project, @connection)
  end

  def publish
    return redirect_to @ad, alert: "Confirm the budget to publish." unless params[:confirm_spend] == "1"

    Ads::Publisher.new(@ad).publish
    redirect_to @ad, notice: @ad.demo? ? "Published in demo mode. Review takes a few seconds." : "Sent to Meta for review."
  rescue Ads::Publisher::Failure => error
    redirect_to @ad, alert: error.message
  end

  def pause
    if Ads::Publisher.new(@ad).pause
      redirect_to @ad, notice: "Ad paused. It has stopped spending."
    else
      flash[:alert] = "Poster could NOT pause this ad. It may still be spending your money. Pause it in Ads Manager now. #{@ad.pause_error}"
      flash[:ads_manager_url] = @ad.ads_manager_url
      redirect_to @ad
    end
  end

  def resume
    Ads::Creator.new(@ad).resume
    redirect_to @ad, notice: "Finishing the setup."
  rescue Ads::Creator::Failure => error
    redirect_to @ad, alert: error.message
  end

  def refresh
    if @ad.manageable_with?(current_project.ads_connection)
      Ads::StatusSync.new(current_project).call([ @ad ])
      redirect_to @ad, notice: "Status and results updated."
    else
      redirect_to @ad, alert: "Reconnect this ad's account to refresh it."
    end
  rescue Ads::StatusSync::Failure => error
    redirect_to @ad, alert: error.message
  end

  def destroy
    Ads::Creator.new(@ad).discard
    redirect_to ads_path, notice: "Ad deleted."
  rescue Ads::Creator::Failure => error
    redirect_to @ad, alert: error.message
  end

  def cities
    country = params[:country].to_s
    query = params[:q].to_s.strip.first(60)
    return render json: [] if query.length < 2 || !Ads::TargetingRules::COUNTRIES.key?(country)

    render json: Ads.client_for(@connection).search_cities(country: country, query: query)
  rescue Meta::Client::Error => error
    @connection.note_error!(error)
    render json: { error: error.display_message }, status: :bad_gateway
  end

  private

  def set_ad
    @ad = current_project.ads.find(params[:id])
  end

  def require_connection!
    @connection = current_project.ads_connection
    reason = Ads::Access.run_block_reason(current_project, @connection)
    redirect_to ads_connection_path, alert: reason if reason
  end

  def build_ad(attributes)
    current_project.ads.new(
      user: current_user,
      demo: @connection.demo?,
      currency: @connection.currency,
      timezone_name: @connection.timezone_name,
      ad_account_id: @connection.ad_account_id,
      page_id: @connection.page_id,
      instagram_user_id: @connection.instagram_user_id,
      phone_number_id: current_project.whatsapp_account&.phone_number_id,
      **attributes.to_h.symbolize_keys
    )
  end

  # A live preview comes from Meta, so the client sees what Meta will show. The
  # demo one is drawn by Poster. Publishing needs one to have been shown.
  def load_preview
    @previews = {}
    return unless @manageable && @ad.meta_creative_id.present? && @ad.state != "creating"

    unless @ad.demo?
      formats = @ad.instagram_user_id.present? ? PREVIEW_FORMATS : PREVIEW_FORMATS.first(1)
      client = Ads.client_for(@connection)
      formats.each do |label, format|
        src = client.preview_src(@ad.meta_creative_id, format)
        @previews[label] = src if src
      end
      return if @previews.empty?
    end
    @ad.update!(previewed_at: Time.current) if @ad.previewed_at.nil?
  rescue Meta::Client::Error => error
    @connection.note_error!(error)
    @preview_error = error.display_message
  end
end
