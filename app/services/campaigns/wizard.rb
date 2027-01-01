module Campaigns
  class Wizard
    def initialize(campaign:, params:, user: nil, project: nil)
      @project = Project.resolve_scope(user: user, project: project) || campaign.project
      @user = user || @project&.owner
      @campaign = campaign
      @params = params
    end

    def save(launch: false)
      assign_campaign
      audience = build_audience
      apply_audience_summary(audience)
      validate_audience(audience, launch: launch)
      validate_consent(audience, launch: launch)
      validate_schedule if launch
      return false if @campaign.errors.any?

      @campaign.valid?
      return false if @campaign.errors.any?

      persist(audience)
      return true unless launch

      scheduled_at = parsed_schedule
      return true if Campaigns::Launcher.call(@campaign, scheduled_at: scheduled_at)

      false
    end

    def audience
      @audience ||= build_audience
    end

    private

    def assign_campaign
      @campaign.name = campaign_params[:name].to_s.strip
      template = @project.templates.approved.find_by(id: campaign_params[:template_id])
      if template
        @campaign.template = template
      else
        @campaign.errors.add(:template, "must be an approved template")
      end
      @campaign.parameter_mappings = parameter_mappings_for(@campaign.template)
      @campaign.default_parameters = default_parameters_for(@campaign.template)
      @campaign.audience_source = audience_source
      @campaign.audience_config = audience_config
      @campaign.consent_source_note = consent_note.presence
      @campaign.media_url = campaign_params[:media_url]
      upload = campaign_params[:media]
      @campaign.media.attach(upload) if upload.respond_to?(:original_filename)
      @campaign.allow_incomplete_draft = incomplete_draft?
      if @campaign.scheduled?
        @campaign.status = "draft"
        @campaign.scheduled_at = nil
      end
    end

    def persist(audience)
      Campaign.transaction do
        @campaign.save!
        replace_recipients(audience) unless incomplete_draft? && audience.recipients.empty? && @campaign.recipients.any?
        record_consent(audience)
        @campaign.update!(total_recipients: @campaign.recipients.count)
      end
    end

    def replace_recipients(audience)
      @campaign.recipients.delete_all
      audience.recipients.each do |row|
        @campaign.recipients.create!(
          phone_number: row.phone,
          parameters: Campaigns::ParameterResolver.call(campaign: @campaign, phone: row.phone, csv_parameters: row.parameters)
        )
      end
    end

    def record_consent(audience)
      return if audience.recipients.empty?
      return unless consent_confirmed? || audience.source == "contacts"

      wording = consent_note.presence || "Opted in on Contacts"
      audience.recipients.each do |row|
        Consent.record!(
          project: @project,
          user: @user,
          phone_number: row.phone,
          source: "campaign_upload",
          wording: wording.truncate(500)
        )
      end
    end

    def validate_audience(audience, launch:)
      audience.errors.each { |message| @campaign.errors.add(:base, message) }
      return if incomplete_draft? && audience.recipients.empty? && audience.errors.empty?
      return if audience.recipients.any? && audience.errors.empty?

      if audience.recipients.empty? && audience.errors.empty?
        if audience.opted_out_excluded.to_i.positive?
          @campaign.errors.add(:base, "Every number on this list opted out or is blocked. They cannot receive messages.")
        else
          @campaign.errors.add(:base, "Add at least one phone number")
        end
      end
      if launch && audience.recipients.empty?
        if audience.opted_out_excluded.to_i.positive?
          @campaign.errors.add(:base, "Every number on this list opted out or is blocked. They cannot receive messages.")
        else
          @campaign.errors.add(:base, "Add at least one phone number")
        end
      end
    end

    def validate_consent(audience, launch:)
      return if incomplete_draft? && !launch
      return unless audience.needs_consent
      return if audience.recipients.empty? && incomplete_draft?

      @campaign.errors.add(:base, "Confirm that everyone on the list opted in") unless consent_confirmed?
      @campaign.errors.add(:base, "Say where the opt-in was collected") if consent_note.blank?
    end

    def validate_schedule
      return unless send_mode == "schedule"

      scheduled_at = parsed_schedule
      if scheduled_at.blank?
        @campaign.errors.add(:base, "Choose a date and time to schedule this campaign")
      elsif scheduled_at <= Time.current
        @campaign.errors.add(:base, "Schedule a time in the future")
      end
    end

    def apply_audience_summary(audience)
      @campaign.invalid_numbers = audience.invalid_numbers
      @campaign.duplicates_removed = audience.duplicates_removed
      @campaign.opted_out_excluded = audience.opted_out_excluded
    end

    def build_audience
      if reuse_saved_csv?
        return saved_csv_audience
      end

      Campaigns::AudienceBuilder.call(
        project: @project,
        user: @user,
        source: audience_source,
        text: audience_text,
        file: @params[:audience_file],
        contact_selection: contact_selection,
        contact_phones: contact_phones,
        tag_id: audience_config["tag_id"],
        list_id: audience_config["list_id"]
      )
    end

    def reuse_saved_csv?
      audience_source == "csv" && !@params[:audience_file].respond_to?(:read) && @campaign.persisted? && @campaign.recipients.any?
    end

    def saved_csv_audience
      rows = @campaign.recipients.map { |recipient| AudienceParser::Row.new(phone: recipient.phone_number, parameters: recipient.parameters) }
      directory = AudienceDirectory.new(@user, project: @project)
      kept = rows.reject { |row| directory.opted_out?(row.phone) }
      AudienceBuilder::Result.new(
        recipients: kept,
        errors: [],
        duplicates_removed: @campaign.duplicates_removed,
        invalid_numbers: Array(@campaign.invalid_numbers),
        opted_out_excluded: rows.size - kept.size,
        needs_consent: kept.any? { |row| !directory.opted_in?(row.phone) },
        source: "csv"
      )
    end

    def audience_text
      @params[:audience_text].presence || @campaign.audience_config.to_h["audience_text"]
    end

    def incomplete_draft?
      @params[:intent].to_s == "draft" && !audience_present?
    end

    def audience_present?
      case audience_source
      when "contacts"
        contact_selection != "picked" || contact_phones.any? || @params[:tag_id].present? || @params[:list_id].present?
      when "csv"
        @params[:audience_file].respond_to?(:read) || @campaign.recipients.any?
      else
        audience_text.to_s.strip.present? || @params[:audience_file].respond_to?(:read)
      end
    end

    def launch_intent?
      @params[:intent].to_s == "launch"
    end

    def audience_source
      source = @params[:audience_source].to_s
      return source if AudienceBuilder::SOURCES.include?(source)
      return "csv" if @params[:audience_file].respond_to?(:read)
      return "contacts" if @params[:contact_selection].present?

      "paste"
    end

    def audience_config
      {
        "contact_selection" => contact_selection,
        "contact_phones" => contact_phones,
        "tag_id" => @params[:tag_id].presence,
        "list_id" => @params[:list_id].presence,
        "audience_text" => audience_text.to_s,
        "consent_confirmed" => consent_confirmed?,
        "send_mode" => send_mode,
        "schedule_date" => @params[:schedule_date].to_s.presence,
        "schedule_time" => @params[:schedule_time].to_s.presence
      }
    end

    def contact_selection
      selection = @params[:contact_selection].to_s
      return selection if %w[all_opted_in picked tag list].include?(selection)

      "all_opted_in"
    end

    def contact_phones
      Array(@params[:contact_phones]).map { |phone| PhoneNumbers.normalize(phone) }.reject(&:blank?).uniq
    end

    def consent_confirmed?
      @params[:consent_confirmed] == "1"
    end

    def consent_note
      @params[:consent_source_note].to_s.strip
    end

    def send_mode
      @params[:send_mode].to_s == "schedule" ? "schedule" : "now"
    end

    def parsed_schedule
      return if send_mode != "schedule"

      if @params[:scheduled_at].present?
        return Time.zone.parse(@params[:scheduled_at].to_s)
      end

      date = @params[:schedule_date].to_s
      time = @params[:schedule_time].to_s
      return if date.blank? || time.blank?

      Time.zone.parse("#{date} #{time}")
    rescue ArgumentError
      nil
    end

    def campaign_params
      raw = @params[:campaign]
      return {}.with_indifferent_access if raw.blank?

      hash = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
      hash.with_indifferent_access.slice(:name, :template_id, :media, :media_url)
    end

    def default_parameters_for(template)
      return {} if template.nil?

      mappings = @campaign.parameter_mappings.to_h.stringify_keys
      from_mappings = mappings.each_with_object({}) do |(key, mapping), memo|
        fallback = mapping.to_h.stringify_keys["fallback"].to_s.strip
        memo[key] = fallback if fallback.present?
      end
      return from_mappings if from_mappings.any? || @params[:parameter_mappings].present?

      raw = @params[:default_parameters]
      return @campaign.default_parameters.to_h if raw.blank?
      return {} unless raw.respond_to?(:each)

      allowed = template.required_parameter_keys
      hash = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
      hash.stringify_keys.slice(*allowed).each_with_object({}) do |(key, value), memo|
        cleaned = value.to_s.strip
        memo[key] = cleaned if cleaned.present?
      end
    end

    def parameter_mappings_for(template)
      return {} if template.nil?

      raw = @params[:parameter_mappings]
      if raw.blank?
        saved = @campaign.parameter_mappings.to_h
        return saved if saved.present?

        return default_parameter_mappings(template)
      end
      return {} unless raw.respond_to?(:each)

      allowed = template.required_parameter_keys
      hash = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
      hash.stringify_keys.slice(*allowed).each_with_object({}) do |(key, mapping), memo|
        data = mapping.respond_to?(:to_unsafe_h) ? mapping.to_unsafe_h : mapping.to_h
        data = data.stringify_keys
        source = data["source"].to_s
        source = "fixed" unless allowed_mapping_source?(source)
        memo[key] = { "source" => source, "fallback" => data["fallback"].to_s.strip }
      end
    end

    def default_parameter_mappings(template)
      template.required_parameter_keys.index_with do |key|
        { "source" => UserAttribute.default_source_for(key), "fallback" => template.example_values[key].to_s }
      end
    end

    def allowed_mapping_source?(source)
      return true if %w[fixed name first_name last_name number phone_number].include?(source)
      return false unless source.start_with?("attribute:")

      key = source.delete_prefix("attribute:")
      @project.contact_attribute_definitions.where("LOWER(key) = ?", key.downcase).exists?
    end
  end
end
