class ContactListsController < ApplicationController
  before_action :require_manager!

  def create
    list = current_project.contact_lists.new(name: params.dig(:contact_list, :name) || params[:name])
    if list.save
      redirect_to contacts_path, notice: "List created."
    else
      redirect_to contacts_path, alert: list.errors.full_messages.to_sentence
    end
  end

  def update
    list = current_project.contact_lists.find(params[:id])
    if list.update(name: params.dig(:contact_list, :name) || params[:name])
      redirect_to contacts_path(list_id: list.id), notice: "List renamed."
    else
      redirect_to contacts_path, alert: list.errors.full_messages.to_sentence
    end
  end

  def import
    list = current_project.contact_lists.find(params[:id])
    result = Contacts::Importer.call(project: current_project, user: current_user, file: params[:file], list: list)
    if result.errors.any? && result.created.zero? && result.updated.zero?
      redirect_to contacts_path(list_id: list.id), alert: result.errors.first
    else
      redirect_to contacts_path(list_id: list.id), notice: "Imported #{result.created + result.updated} contacts into #{list.name}."
    end
  end
end
