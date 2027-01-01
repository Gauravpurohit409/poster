require "csv"

class CampaignsController < ApplicationController
  before_action :require_manager!
  before_action :set_campaign, only: %i[show edit update launch cancel destroy export invalid_numbers]
  before_action :load_wizard_collections, only: %i[new create edit update audience_preview download_invalid]

  def index
    @list = Campaigns::ListQuery.new(current_user, params, project: current_project).call
    @campaigns = @list.campaigns
  end

  def new
    @template = selected_template
    @campaign = current_project.campaigns.new(name: default_campaign_name, audience_source: "paste", template: @template)
    @directory = Campaigns::AudienceDirectory.new(current_user, project: current_project)
    apply_broadcast_prefill
    prepare_wizard
  end

  def create
    @campaign = current_project.campaigns.new
    persist_wizard
  end

  def edit
    unless @campaign.editable?
      redirect_to @campaign, alert: "Only a draft or scheduled campaign can be edited."
      return
    end

    @template = selected_template || @campaign.template
    @directory = Campaigns::AudienceDirectory.new(current_user, project: current_project)
    prepare_wizard
    render :new
  end

  def update
    unless @campaign.editable?
      redirect_to @campaign, alert: "Only a draft or scheduled campaign can be edited."
      return
    end

    persist_wizard
  end

  def show
    load_campaign_results
  end

  def export
    query = Campaigns::RecipientQuery.new(@campaign, filter_params)
    names = helpers.campaign_contact_names(@campaign, query.relation)
    csv = CSV.generate do |out|
      out << %w[phone name status error_code failure_reason sent_at delivered_at read_at variables]
      query.relation.find_each do |recipient|
        out << [
          recipient.phone_number,
          helpers.recipient_display_name(recipient, names),
          recipient.status,
          recipient.error_code,
          recipient.error_message,
          recipient.sent_at&.iso8601,
          recipient.delivered_at&.iso8601,
          recipient.read_at&.iso8601,
          recipient.parameters.to_h.to_json
        ]
      end
    end
    send_data csv, filename: "#{@campaign.name.parameterize.presence || "campaign"}-recipients.csv", type: "text/csv"
  end

  def sample
    template = current_project.templates.approved.find(params[:template_id])
    headers = [ "phone" ] + template.required_parameter_keys
    csv = CSV.generate do |out|
      out << headers
      out << [ "919800011111", *template.required_parameter_keys.map { |key| template.example_values[key] } ]
    end
    send_data csv, filename: "#{template.name}_audience.csv", type: "text/csv"
  end

  def audience_preview
    @template = selected_template
    audience = preview_audience
    render json: audience_summary_json(audience)
  end

  def download_invalid
    @template = selected_template
    numbers = preview_audience.invalid_numbers
    csv = CSV.generate do |out|
      out << [ "invalid_number" ]
      numbers.each { |number| out << [ number ] }
    end
    send_data csv, filename: "invalid_numbers.csv", type: "text/csv"
  end

  def invalid_numbers
    csv = CSV.generate do |out|
      out << [ "invalid_number" ]
      Array(@campaign.invalid_numbers).each { |number| out << [ number ] }
    end
    send_data csv, filename: "#{@campaign.name.parameterize.presence || "campaign"}_invalid_numbers.csv", type: "text/csv"
  end

  def launch
    apply_variant_template
    return if performed?

    scheduled_at = parsed_schedule
    if Campaigns::Launcher.call(@campaign, scheduled_at: scheduled_at)
      @campaign.reload
      notice = @campaign.scheduled? ? "Campaign scheduled for #{view_context.stamp(@campaign.scheduled_at)}." : "Campaign is sending."
      redirect_to @campaign, notice: notice
    else
      load_campaign_results
      render :show, status: :unprocessable_entity
    end
  end

  def cancel
    @campaign.with_lock do
      if @campaign.scheduled?
        @campaign.update!(status: "draft", scheduled_at: nil)
      else
        @campaign.errors.add(:base, "Only a scheduled campaign can be pulled back")
      end
    end

    if @campaign.errors.empty? && @campaign.draft?
      redirect_to @campaign, notice: "Schedule cleared. The campaign is a draft again."
    else
      redirect_to @campaign, alert: @campaign.errors.full_messages.to_sentence.presence || "Could not cancel the schedule."
    end
  end

  def destroy
    unless @campaign.draft?
      redirect_to @campaign, alert: "Only drafts can be deleted."
      return
    end

    @campaign.destroy!
    redirect_to campaigns_path, notice: "Draft deleted."
  end

  private

  def persist_wizard
    wizard = Campaigns::Wizard.new(user: current_user, project: current_project, campaign: @campaign, params: params)
    launch = params[:intent].to_s == "launch"
    if wizard.save(launch: launch)
      @campaign.reload
      if launch
        notice = @campaign.scheduled? ? "Campaign scheduled for #{view_context.stamp(@campaign.scheduled_at)}." : "Campaign is sending."
        redirect_to @campaign, notice: notice
      else
        notice = "Campaign saved as a draft. Launch it when the audience looks right."
        excluded = @campaign.opted_out_excluded.to_i
        if excluded.positive?
          noun = excluded == 1 ? "number was" : "numbers were"
          notice = "#{notice} #{excluded} opted-out or blocked #{noun} excluded."
        end
        redirect_to @campaign, notice: notice
      end
    else
      @template = @campaign.template || selected_template || @approved_templates.first
      @directory = Campaigns::AudienceDirectory.new(current_user, project: current_project)
      prepare_wizard
      render :new, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordInvalid
    @template = @campaign.template || selected_template || @approved_templates.first
    @directory = Campaigns::AudienceDirectory.new(current_user, project: current_project)
    prepare_wizard
    render :new, status: :unprocessable_entity
  end

  def apply_broadcast_prefill
    return if session[:broadcast_audience].blank?

    phones = Array(session.delete(:broadcast_audience)).map { |phone| PhoneNumbers.normalize(phone) }.reject(&:blank?)
    @broadcast_excluded = session.delete(:broadcast_excluded).to_i
    @broadcast_phones = phones
  end

  def prepare_wizard
    @start_step = wizard_start_step
    config = @campaign.audience_config.to_h
    if @broadcast_phones.present?
      @audience_source = "contacts"
      @contact_selection = "picked"
      @contact_phones = @broadcast_phones
      @audience_text = @broadcast_phones.join("\n")
    else
      @audience_source = params[:audience_source].presence || @campaign.audience_source.presence || "paste"
      @contact_selection = params[:contact_selection].presence || config["contact_selection"].presence || "all_opted_in"
      @contact_phones = Array(params[:contact_phones].presence || config["contact_phones"])
      @audience_text = params[:audience_text].presence || config["audience_text"].presence || saved_audience_text
    end
    @tag_id = params[:tag_id].presence || config["tag_id"]
    @list_id = params[:list_id].presence || config["list_id"]
    @consent_source_note = params[:consent_source_note].presence || @campaign.consent_source_note
    @consent_confirmed = params[:consent_confirmed] == "1" || config["consent_confirmed"] == true
    @send_mode = params[:send_mode].presence || config["send_mode"].presence || (@campaign.scheduled_at.present? ? "schedule" : "now")
    @schedule_date = params[:schedule_date].presence || config["schedule_date"].presence || @campaign.scheduled_at&.in_time_zone&.strftime("%Y-%m-%d")
    @schedule_time = params[:schedule_time].presence || config["schedule_time"].presence || @campaign.scheduled_at&.in_time_zone&.strftime("%H:%M")
    @template_send_counts = template_send_counts
    @preview_audience = preview_audience if @template
  end

  def wizard_start_step
    return 2 if @campaign.errors.any?
    return 1 if @campaign.new_record?

    1
  end

  def preview_audience
    config = @campaign&.audience_config.to_h
    Campaigns::AudienceBuilder.call(
      user: current_user,
      project: current_project,
      source: params[:audience_source].presence || @audience_source || @campaign&.audience_source || "paste",
      text: params[:audience_text].presence || @audience_text || config["audience_text"] || saved_audience_text,
      file: params[:audience_file],
      contact_selection: params[:contact_selection].presence || @contact_selection || config["contact_selection"],
      contact_phones: params[:contact_phones].presence || @contact_phones || config["contact_phones"],
      tag_id: params[:tag_id].presence || @tag_id || config["tag_id"],
      list_id: params[:list_id].presence || @list_id || config["list_id"]
    )
  end

  def audience_summary_json(audience)
    rate = @template ? Campaign::DELIVERY_RATES.fetch(@template.category, 0) : 0
    {
      total: audience.recipients.size,
      duplicates_removed: audience.duplicates_removed,
      invalid_numbers: audience.invalid_numbers,
      opted_out_excluded: audience.opted_out_excluded,
      needs_consent: audience.needs_consent,
      estimated_cost: (rate * audience.recipients.size).to_s,
      errors: audience.errors
    }
  end

  def saved_audience_text
    return "" unless @campaign&.persisted?

    @campaign.recipients.order(:id).map(&:phone_number).join("\n")
  end

  def load_wizard_collections
    @approved_templates = current_project.templates.approved.order(:name)
  end

  def selected_template
    requested_id = params[:template_id].presence || params.dig(:campaign, :template_id)
    requested = @approved_templates.find_by(id: requested_id) if requested_id.present?
    requested || (@campaign if @campaign&.persisted?)&.template || @approved_templates.first
  end

  def template_send_counts
    Campaign.where(project_id: current_project.id, template_id: @approved_templates.map(&:id)).group(:template_id).sum(:sent_count)
  end

  def apply_variant_template
    if params[:variant_template_id].blank?
      @campaign.variant_template = nil
      return
    end

    chosen = current_project.templates.approved.find_by(id: params[:variant_template_id])
    if chosen.nil?
      @campaign.errors.add(:base, "Choose an approved template for version B")
      load_campaign_results
      render :show, status: :unprocessable_entity
      return
    end

    @campaign.variant_template = chosen
    return if @campaign.valid?

    load_campaign_results
    render :show, status: :unprocessable_entity
  end

  def set_campaign
    @campaign = current_project.campaigns.includes(:template, :variant_template).find(params[:id])
  end

  def load_campaign_results
    @query = Campaigns::RecipientQuery.new(@campaign, filter_params)
    @results = Campaigns::Results.new(@campaign)
    @recipients = @query.paginated
    @recipient_names = helpers.campaign_contact_names(@campaign, @recipients)
  end

  def filter_params
    params.permit(:funnel, :status, :q, :page, :per)
  end

  def parsed_schedule
    return if params[:scheduled_at].blank?

    Time.zone.parse(params[:scheduled_at])
  rescue ArgumentError
    nil
  end

  def default_campaign_name
    return "" if @template.nil?

    "#{@template.name.tr("_", " ").capitalize} · #{Time.zone.today.strftime("%-d %b")}"
  end
end
