module Campaigns
  class AudienceBuilder
    SOURCES = %w[contacts paste csv].freeze
    Result = Struct.new(
      :recipients, :errors, :duplicates_removed, :invalid_numbers, :opted_out_excluded, :needs_consent, :source,
      keyword_init: true
    )

    def self.call(source:, user: nil, project: nil, text: nil, file: nil, contact_selection: nil, contact_phones: nil, tag_id: nil, list_id: nil)
      new(
        user: user,
        project: project,
        source: source,
        text: text,
        file: file,
        contact_selection: contact_selection,
        contact_phones: contact_phones,
        tag_id: tag_id,
        list_id: list_id
      ).call
    end

    def initialize(source:, text:, file:, contact_selection:, contact_phones:, tag_id:, list_id:, user: nil, project: nil)
      @user = user
      @project = Project.resolve_scope(user: user, project: project)
      @source = SOURCES.include?(source.to_s) ? source.to_s : inferred_source(text, file)
      @text = text
      @file = file
      @contact_selection = contact_selection.to_s.presence || "all_opted_in"
      @contact_phones = Array(contact_phones).map { |phone| PhoneNumbers.normalize(phone) }.reject(&:blank?)
      @tag_id = tag_id
      @list_id = list_id
      @directory = AudienceDirectory.new(@user, project: @project)
    end

    def call
      parsed = rows_for_source
      kept, opted_out = exclude_opted_out(parsed.recipients)
      Result.new(
        recipients: kept,
        errors: parsed.errors,
        duplicates_removed: parsed.duplicates_removed,
        invalid_numbers: parsed.invalid_numbers,
        opted_out_excluded: opted_out,
        needs_consent: needs_consent?(kept),
        source: @source
      )
    end

    private

    def inferred_source(text, file)
      return "csv" if file.respond_to?(:read)
      return "paste" if text.present?

      "paste"
    end

    def rows_for_source
      case @source
      when "contacts"
        contact_rows
      when "csv"
        AudienceParser.call(text: nil, file: @file)
      else
        AudienceParser.call(text: @text, file: @file)
      end
    end

    def contact_rows
      phones = selected_contact_phones
      recipients = phones.filter_map do |phone|
        next unless PhoneNumbers.valid?(phone)

        AudienceParser::Row.new(phone: phone, parameters: {})
      end
      AudienceParser::Result.new(recipients: recipients, errors: [], duplicates_removed: 0, invalid_numbers: [])
    end

    def selected_contact_phones
      case @contact_selection
      when "picked"
        @contact_phones
      when "tag"
        @directory.from_tag(@tag_id)
      when "list"
        @directory.from_list(@list_id)
      else
        @directory.opted_in_phones
      end
    end

    def exclude_opted_out(rows)
      kept = []
      excluded = 0
      rows.each do |row|
        if @directory.opted_out?(row.phone)
          excluded += 1
        else
          kept << row
        end
      end
      [ kept, excluded ]
    end

    def needs_consent?(rows)
      return false if rows.empty?
      return false if @source == "contacts" && rows.all? { |row| @directory.opted_in?(row.phone) }

      rows.any? { |row| !@directory.opted_in?(row.phone) }
    end
  end
end
