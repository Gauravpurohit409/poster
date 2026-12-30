class InboxController < ApplicationController
  def index
    if params[:view] == "contacts"
      redirect_to contacts_path
      return
    end

    @messages = current_user.whatsapp_account.inbound_messages.order(received_at: :desc).limit(100)
  end
end
