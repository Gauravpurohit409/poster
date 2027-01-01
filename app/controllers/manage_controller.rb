class ManageController < ApplicationController
  before_action :require_manager!

  def show
    load_manage
  end

  def update_opt_settings
    setting = OptSetting.ensure_for!(current_project)
    if setting.update(opt_setting_params)
      redirect_to manage_path(anchor: "opt"), notice: "Opt-in and opt-out settings saved."
    else
      load_manage
      @opt_setting = setting
      render :show, status: :unprocessable_entity
    end
  end

  def create_tag
    tag = current_project.tags.new(name: params[:name])
    save_and_return(tag, "Tag saved.", "tags")
  end

  def update_tag
    tag = current_project.tags.find(params[:id])
    tag.name = params[:name]
    save_and_return(tag, "Tag renamed.", "tags")
  end

  def destroy_tag
    current_project.tags.find(params[:id]).destroy!
    redirect_to manage_path(anchor: "tags"), notice: "Tag deleted. Contacts were left in place."
  end

  def create_list
    list = current_project.contact_lists.new(name: params[:name])
    save_and_return(list, "List saved.", "lists")
  end

  def update_list
    list = current_project.contact_lists.find(params[:id])
    list.name = params[:name]
    save_and_return(list, "List renamed.", "lists")
  end

  def destroy_list
    current_project.contact_lists.find(params[:id]).destroy!
    redirect_to manage_path(anchor: "lists"), notice: "List deleted. Contacts were left in place."
  end

  def create_attribute
    definition = current_project.contact_attribute_definitions.new(attribute_params)
    definition.position = current_project.contact_attribute_definitions.count
    save_and_return(definition, "Attribute saved.", "attributes")
  end

  def update_attribute
    definition = current_project.contact_attribute_definitions.find(params[:id])
    definition.assign_attributes(attribute_params)
    save_and_return(definition, "Attribute saved.", "attributes")
  end

  def destroy_attribute
    definition = current_project.contact_attribute_definitions.find(params[:id])
    ContactAttribute.where(contact_id: current_project.contacts.select(:id)).where("LOWER(key) = ?", definition.key.downcase).delete_all
    definition.destroy!
    redirect_to manage_path(anchor: "attributes"), notice: "Attribute deleted."
  end

  def move_attribute
    definition = current_project.contact_attribute_definitions.find(params[:id])
    neighbor = attribute_neighbor(definition, params[:direction])
    if neighbor
      definition.position, neighbor.position = neighbor.position, definition.position
      definition.save!
      neighbor.save!
    end
    redirect_to manage_path(anchor: "attributes")
  end

  def invite
    require_owner!
    return if performed?

    invite = current_project.invites.new(email: params[:email], role: params[:role], invited_by: current_user)
    if invite.save
      redirect_to manage_path(anchor: "team"), notice: "Invite created. Copy the accept link and send it to #{invite.email}."
    else
      redirect_to manage_path(anchor: "team"), alert: invite.errors.full_messages.to_sentence
    end
  end

  def update_member
    require_owner!
    return if performed?

    membership = current_project.memberships.find(params[:id])
    role = params[:role].to_s
    if membership.owner? && role != "owner" && current_project.owners.count == 1
      redirect_to manage_path(anchor: "team"), alert: "The last owner cannot be changed."
      return
    end

    membership.update!(role: role)
    redirect_to manage_path(anchor: "team"), notice: "Role updated.#{released_ads_note(membership)}"
  end

  def remove_member
    require_owner!
    return if performed?

    membership = current_project.memberships.find(params[:id])
    if membership.owner? && current_project.owners.count == 1
      redirect_to manage_path(anchor: "team"), alert: "The last owner cannot be removed."
      return
    end

    removed_user_id = membership.user_id
    membership.destroy!
    successor_id = current_project.owner_id
    if successor_id && current_project.workspace_owned_by?(removed_user_id)
      current_project.reassign_workspace_owner!(successor_id)
    end
    redirect_to manage_path(anchor: "team"), notice: "Member removed.#{released_ads_note(membership)}"
  end

  private

  def released_ads_note(membership)
    result = membership.released_ads
    return "" unless result

    warn_about_unpaused_ads(result)
    paused = result.paused.any? ? " #{helpers.pluralize(result.paused.size, "running ad")} paused." : ""
    " They had connected this project's ads, so ads need to be reconnected.#{paused}"
  end

  def load_manage
    @opt_setting = OptSetting.ensure_for!(current_project)
    @tags = current_project.tags.order(:name)
    @lists = current_project.contact_lists.order(:name)
    @attributes = current_project.contact_attribute_definitions.order(:position, :id)
    @memberships = current_project.memberships.includes(:user).order(:id)
    @invites = current_project.invites.pending.order(:created_at)
  end

  def opt_setting_params
    permitted = params.require(:opt_setting).permit(
      :opt_out_reply_enabled, :opt_in_reply_enabled, :opt_out_reply, :opt_in_reply,
      :opt_out_keywords, :opt_in_keywords
    )
    permitted[:opt_out_reply_enabled] = permitted[:opt_out_reply_enabled] == "1"
    permitted[:opt_in_reply_enabled] = permitted[:opt_in_reply_enabled] == "1"
    permitted
  end

  def attribute_params
    params.permit(:key, :label, :position)
  end

  def attribute_neighbor(definition, direction)
    ordered = current_project.contact_attribute_definitions.order(:position, :id).to_a
    index = ordered.index(definition)
    return if index.nil?
    return ordered[index - 1] if direction.to_s == "up" && index.positive?

    ordered[index + 1] unless direction.to_s == "up"
  end

  def save_and_return(record, notice, anchor)
    if record.save
      redirect_to manage_path(anchor: anchor), notice: notice
    else
      redirect_to manage_path(anchor: anchor), alert: record.errors.full_messages.to_sentence
    end
  end
end
