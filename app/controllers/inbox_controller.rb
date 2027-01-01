class InboxController < ApplicationController
  def index
    if params[:view] == "contacts"
      redirect_to contacts_path
      return
    end

    account = current_project.whatsapp_account
    @inbound = account.inbound_messages.order(received_at: :desc).limit(100)
    @outbound = current_project.outbound_messages.order(sent_at: :desc).limit(100)
    @threads = build_threads
    @selected = params[:number].presence || @threads.keys.first
    @window_open = @selected.present? && Inbox::SessionReply.inside_window?(account, @selected)
  end

  def reply
    account = current_project.whatsapp_account
    message = Inbox::SessionReply.call(
      account: account,
      user: current_user,
      to: params[:number],
      body: params[:body]
    )
    redirect_to inbox_path(number: message.to_number), notice: "Reply sent."
  rescue ArgumentError => error
    redirect_to inbox_path(number: params[:number]), alert: error.message
  rescue Meta::Client::Error => error
    redirect_to inbox_path(number: params[:number]), alert: error.message
  end

  private

  def build_threads
    threads = Hash.new { |hash, key| hash[key] = [] }
    @inbound.each do |message|
      threads[message.from_number] << { direction: "in", body: message.body, at: message.received_at }
    end
    @outbound.each do |message|
      threads[message.to_number] << { direction: "out", body: message.body, at: message.sent_at, kind: message.kind }
    end
    threads.each_value { |messages| messages.sort_by! { |message| message[:at] } }
    threads.sort_by { |_number, messages| messages.last[:at] }.reverse.to_h
  end
end
