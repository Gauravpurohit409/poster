class SettingsController < ApplicationController
  before_action :require_manager!

  def show
    @account = current_project.whatsapp_account
  end

  def update
    @account = current_project.whatsapp_account
    if params.dig(:whatsapp_account, :demo_mode).to_s == "0"
      @account.errors.add(:base, "Use Embedded Signup to connect a live WhatsApp account.")
      render :show, status: :unprocessable_entity
      return
    end

    attributes = account_params
    attributes.delete(:access_token) if attributes[:access_token].blank?
    attributes[:demo_mode] = true

    if @account.update(attributes)
      redirect_to settings_path, notice: "WhatsApp connection saved."
    else
      render :show, status: :unprocessable_entity
    end
  end

  def connect
    @account = current_project.whatsapp_account
    unless Meta::AppConfig.embedded_signup_ready?
      @account.errors.add(:base, "Embedded Signup is not configured")
      render :show, status: :unprocessable_entity
      return
    end
    unless Meta::EmbeddedSignup.acceptable?(code: params[:code], waba_id: params[:waba_id], phone_number_id: params[:phone_number_id])
      @account.errors.add(:base, "Check the signup code and account ids, then try again.")
      render :show, status: :unprocessable_entity
      return
    end

    if Meta::EmbeddedSignup.connect(account: @account, code: params[:code], waba_id: params[:waba_id], phone_number_id: params[:phone_number_id])
      redirect_to settings_path, notice: "WhatsApp connected."
      pause_ads_for_other_numbers
    else
      Rails.logger.warn("Embedded Signup failed for account #{@account.id}: #{@account.errors.full_messages.to_sentence}")
      render :show, status: :unprocessable_entity
    end
  end

  def disconnect
    @account = current_project.whatsapp_account
    ads = nil
    disconnected = AdsConnection.locked_for(current_project) do
      ads = Ads::PauseAll.call(current_project)
      Meta::EmbeddedSignup.disconnect(account: @account)
    end
    if disconnected
      paused = ads.paused.any? ? " #{helpers.pluralize(ads.paused.size, "running ad")} paused." : ""
      redirect_to settings_path, notice: "WhatsApp disconnected.#{paused}"
    else
      redirect_to settings_path, alert: @account.errors.full_messages.to_sentence
    end
    warn_about_unpaused_ads(ads)
  end

  private

  # An ad opens a chat with the number it was made for.
  def pause_ads_for_other_numbers
    stale = current_project.ads.may_be_spending.where.not(phone_number_id: @account.phone_number_id).or(
      current_project.ads.may_be_spending.where(phone_number_id: nil)
    )
    warn_about_unpaused_ads(Ads::PauseAll.call(current_project, ads: stale))
  end

  def account_params
    # Account and number ids only come from Meta's signup, so a demo workspace
    # cannot claim another business's number.
    params.require(:whatsapp_account).permit(:demo_mode, :display_phone, :access_token)
  end
end
