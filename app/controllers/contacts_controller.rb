class ContactsController < ApplicationController
  before_action :require_manager!, except: %i[index show edit update]
  before_action :sync_directory, only: %i[index export]
  before_action :set_contact, only: %i[show edit update]

  def index
    load_index
  end

  def show
    redirect_to edit_contact_path(@contact)
  end

  def new
    @contact = current_project.contacts.new(source: "website_form")
    @lists = current_project.contact_lists.order(:name)
    @definitions = current_project.contact_attribute_definitions.order(:position, :id)
  end

  def create
    @contact = current_project.contacts.new(contact_params)
    @contact.require_opt_in_source = true
    @lists = current_project.contact_lists.order(:name)
    @definitions = current_project.contact_attribute_definitions.order(:position, :id)
    unless Contact::OPT_IN_SOURCES.key?(@contact.source)
      @contact.errors.add(:source, "is required")
    end

    if @contact.errors.empty? && @contact.save
      persist_associations(@contact)
      record_opt_in(@contact)
      redirect_to contacts_path, notice: "Contact saved."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @definitions = current_project.contact_attribute_definitions.order(:position, :id)
    @lists = current_project.contact_lists.order(:name)
  end

  def update
    @definitions = current_project.contact_attribute_definitions.order(:position, :id)
    @lists = current_project.contact_lists.order(:name)

    if agent?
      @contact.update(contact_params.slice(:first_name, :last_name))
      @contact.apply_attribute_values!(params.dig(:contact, :attribute_values) || {})
      redirect_to edit_contact_path(@contact), notice: "Attributes saved."
      return
    end

    if @contact.update(contact_params.slice(:first_name, :last_name, :phone_number, :source))
      persist_associations(@contact, replace_tags: true)
      redirect_to edit_contact_path(@contact), notice: "Contact saved."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def import
    @lists = current_project.contact_lists.order(:name)
    @list = current_project.contact_lists.find_by(id: params[:list_id])
  end

  def create_import
    list = current_project.contact_lists.find_by(id: params[:list_id])
    result = Contacts::Importer.call(project: current_project, user: current_user, file: params[:file], list: list)
    if result.errors.any? && result.created.zero? && result.updated.zero?
      @lists = current_project.contact_lists.order(:name)
      @list = list
      @import_errors = result.errors
      render :import, status: :unprocessable_entity
    else
      notice = "Imported #{result.created} new and #{result.updated} existing contacts."
      notice = "#{notice} #{result.errors.size} rows were skipped." if result.errors.any?
      redirect_to contacts_path, notice: notice
    end
  end

  def export
    contacts = export_contacts
    csv = Contacts::Exporter.call(contacts: contacts)
    send_data csv, filename: "contacts-#{Time.zone.today}.csv", type: "text/csv"
  end

  def bulk
    contacts = selected_contacts
    if contacts.empty?
      redirect_to contacts_path, alert: "Select at least one contact."
      return
    end

    case params[:bulk_action]
    when "add_to_list"
      add_to_list(contacts)
    when "manage_tags"
      manage_tags(contacts)
    when "block"
      contacts.find_each { |contact| contact.update!(blocked_at: Time.current) }
      redirect_to contacts_path, notice: "Blocked #{contacts.size} contacts. They stay excluded from every send."
    when "opt_out"
      contacts.find_each do |contact|
        Consent.revoke!(project: current_project, phone_number: contact.phone_number, bsuid: contact.bsuid, reason: "blocked_from_contacts")
      end
      redirect_to contacts_path, notice: "Opted out #{contacts.size} contacts. They stay excluded from every send."
    when "export"
      csv = Contacts::Exporter.call(contacts: contacts.preload(:tags, :contact_lists, :contact_attributes))
      send_data csv, filename: "contacts-selection-#{Time.zone.today}.csv", type: "text/csv"
    else
      redirect_to contacts_path, alert: "Choose an action for the selected contacts."
    end
  end

  def broadcast
    contacts = selected_contacts
    reachable, without_number = contacts.partition { |contact| contact.phone_number.present? }
    sendable = reachable.select(&:sendable?)
    excluded = reachable.size - sendable.size
    if sendable.empty?
      redirect_to contacts_path, alert: "None of the selected contacts can receive a broadcast. Opted-out and blocked contacts are always excluded.#{no_number_note(without_number.size)}"
      return
    end

    session[:broadcast_audience] = sendable.map(&:phone_number)
    session[:broadcast_excluded] = excluded
    notice = "Audience preselected from Contacts."
    if excluded.positive?
      noun = excluded == 1 ? "contact was" : "contacts were"
      notice = "#{notice} #{excluded} opted-out or blocked #{noun} excluded."
    end
    redirect_to new_campaign_path, notice: "#{notice}#{no_number_note(without_number.size)}"
  end

  private

  def set_contact
    @contact = current_project.contacts.find(params[:id])
  end

  # Campaign templates are addressed by phone number.
  def no_number_note(count)
    return "" if count.zero?

    " #{count} #{count == 1 ? "contact has" : "contacts have"} no phone number and cannot receive a campaign."
  end

  def sync_directory
    Contacts::SyncDirectory.call(current_project)
  end

  def load_index
    @query = Contacts::Query.new(project: current_project, params: params)
    @result = @query.call
    @contacts = @result.records
    @lists = current_project.contact_lists.order(:name)
    @tags = current_project.tags.order(:name)
    @definitions = current_project.contact_attribute_definitions.order(:position, :id)
    @filters = parsed_filters
    preload_consents(@contacts)
    @total_contacts = current_project.contacts.count
  end

  def preload_consents(contacts)
    consents = current_project.consents
      .for_identity(phones: contacts.map(&:phone_number), bsuids: contacts.map(&:bsuid))
      .to_a
    by_phone = consents.select(&:phone_number).index_by(&:phone_number)
    by_bsuid = consents.select(&:bsuid).index_by(&:bsuid)
    contacts.each do |contact|
      matches = [ by_phone[contact.phone_number], by_bsuid[contact.bsuid] ].compact
      contact.consent_record = matches.find { |consent| !consent.active? } || matches.first
    end
  end

  def contact_params
    params.require(:contact).permit(:name, :first_name, :last_name, :phone_number, :source, :tag_names, :list_id, :attribute_pairs, attribute_values: {})
  end

  def persist_associations(contact, replace_tags: false)
    if replace_tags
      contact.replace_tag_names!(contact.tag_names.presence || params.dig(:contact, :tag_names))
    else
      contact.apply_tag_names!(contact.tag_names.presence || params.dig(:contact, :tag_names))
    end
    values = params.dig(:contact, :attribute_values)
    if values.present?
      contact.apply_attribute_values!(values)
    else
      contact.apply_attribute_pairs!(contact.attribute_pairs.presence || params.dig(:contact, :attribute_pairs))
    end
    list = current_project.contact_lists.find_by(id: contact.list_id.presence || params.dig(:contact, :list_id))
    contact.add_to_list!(list)
  end

  def record_opt_in(contact)
    Consent.record!(
      project: current_project,
      phone_number: contact.phone_number,
      source: contact.source,
      wording: "Added from Contacts with source #{contact.source_label}"
    )
  end

  def selected_contacts
    ids = Array(params[:contact_ids]).map(&:to_i).reject(&:zero?)
    current_project.contacts.where(id: ids)
  end

  def add_to_list(contacts)
    list = current_project.contact_lists.find_by(id: params[:list_id])
    if list.nil?
      redirect_to contacts_path, alert: "Choose a list."
      return
    end

    contacts.find_each { |contact| contact.add_to_list!(list) }
    redirect_to contacts_path, notice: "Added #{contacts.size} contacts to #{list.name}."
  end

  def manage_tags(contacts)
    names = params[:tag_names].to_s
    if names.strip.blank?
      redirect_to contacts_path, alert: "Enter at least one tag."
      return
    end

    contacts.find_each do |contact|
      if params[:tag_mode] == "remove"
        names.split(",").map(&:strip).reject(&:blank?).each do |name|
          tag = current_project.tags.where("LOWER(name) = ?", name.downcase).first
          contact.tags.delete(tag) if tag
        end
      else
        contact.apply_tag_names!(names)
      end
    end
    redirect_to contacts_path, notice: "Updated tags on #{contacts.size} contacts."
  end

  def export_contacts
    if params[:contact_ids].present?
      selected_contacts.preload(:tags, :contact_lists, :contact_attributes)
    else
      Contacts::Query.new(project: current_project, params: params).filtered_scope.preload(:tags, :contact_lists, :contact_attributes)
    end
  end

  def parsed_filters
    raw = params[:filters]
    return [] if raw.blank?

    JSON.parse(raw)
  rescue JSON::ParserError
    []
  end
end
