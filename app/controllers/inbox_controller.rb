class InboxController < ApplicationController
  before_action :require_manager!, only: :demo_lead

  def index
    if params[:view] == "contacts"
      redirect_to contacts_path
      return
    end

    @account = current_project.whatsapp_account
    @conversations = Inbox::Conversations.call(account: @account)
    @selected = selected_conversation
    @window_open = @selected.present? &&
      Inbox::SessionReply.open_message(@account, phone: @selected.phone, bsuid: @selected.bsuid).present?
  end

  def reply
    message = Inbox::SessionReply.call(
      account: current_project.whatsapp_account,
      user: current_user,
      to: params[:number],
      bsuid: params[:bsuid],
      body: params[:body]
    )
    redirect_to inbox_path(message.to_number ? { number: message.to_number } : { bsuid: message.to_bsuid }), notice: "Reply sent."
  rescue ArgumentError => error
    redirect_to inbox_path(thread_params), alert: error.message
  rescue Meta::Client::Error => error
    redirect_to inbox_path(thread_params), alert: error.display_message
  end

  def demo_lead
    Inbox::DemoLead.call(account: current_project.whatsapp_account, username_only: params[:kind] == "username")
    redirect_to inbox_path, notice: "Sample lead received. Nothing was sent to Meta."
  rescue ArgumentError => error
    redirect_to inbox_path, alert: error.message
  end

  private

  def selected_conversation
    number = PhoneNumbers.normalize(params[:number]).presence
    bsuid = params[:bsuid].presence
    return @conversations.first if number.nil? && bsuid.nil?

    @conversations.find { |conversation| conversation.matches?(number: number, bsuid: bsuid) }
  end

  def thread_params
    params.permit(:number, :bsuid).to_h.symbolize_keys.compact_blank
  end
end
