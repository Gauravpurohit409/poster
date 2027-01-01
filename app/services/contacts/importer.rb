require "csv"

module Contacts
  class Importer
    Result = Struct.new(:created, :updated, :errors, keyword_init: true)

    def self.call(file:, list: nil, user: nil, project: nil)
      new(user: user, project: project, file: file, list: list).call
    end

    def initialize(file:, list:, user: nil, project: nil)
      @project = Project.resolve_scope(user: user, project: project)
      @user = user || @project&.owner
      @file = file
      @list = list
    end

    def call
      created = 0
      updated = 0
      errors = []
      return Result.new(created: 0, updated: 0, errors: [ "Choose a CSV file" ]) unless @file.respond_to?(:read)

      table = CSV.parse(@file.read.to_s.sub("\uFEFF", ""), headers: true, skip_blanks: true)
      phone_header = table.headers.compact.find { |header| %w[phone phone_number number].include?(header.to_s.strip.downcase) }
      if phone_header.nil?
        return Result.new(created: 0, updated: 0, errors: [ "The CSV needs a phone column" ])
      end

      table.each_with_index do |row, index|
        phone = PhoneNumbers.normalize(row[phone_header])
        unless PhoneNumbers.valid?(phone)
          errors << "Row #{index + 2}: #{row[phone_header]} is not a phone number with a country code"
          next
        end

        contact = @project.contacts.find_or_initialize_by(phone_number: phone)
        new_record = contact.new_record?
        apply_import_names(contact, row)
        source = normalize_source(row["source"])
        contact.source = source if source.present? || new_record
        contact.source = "manual_entry" if contact.source.blank?
        contact.save!

        contact.apply_tag_names!(row["tags"]) if row["tags"].present?
        apply_import_attributes(contact, row)
        list = @list || find_list(row["list"])
        contact.add_to_list!(list)
        record_consent(contact)

        new_record ? created += 1 : updated += 1
      rescue ActiveRecord::RecordInvalid => error
        errors << "Row #{index + 2}: #{error.record.errors.full_messages.to_sentence}"
      end

      Result.new(created: created, updated: updated, errors: errors)
    rescue CSV::MalformedCSVError => error
      Result.new(created: 0, updated: 0, errors: [ "Could not read that CSV (#{error.message})" ])
    end

    private

    def normalize_source(value)
      raw = value.to_s.strip
      return if raw.blank?

      key = raw.downcase.tr(" -", "_")
      return key if Contact::SOURCES.key?(key)

      Contact::OPT_IN_SOURCES.key(raw) || Contact::SOURCES.key(raw)
    end

    def find_list(name)
      cleaned = name.to_s.strip
      return if cleaned.blank?

      @project.contact_lists.where("LOWER(name) = ?", cleaned.downcase).first || @project.contact_lists.create!(name: cleaned)
    end

    def apply_import_names(contact, row)
      first = header_value(row, "first_name", "firstname")
      last = header_value(row, "last_name", "lastname")
      full = header_value(row, "name")
      if first.present? || last.present?
        contact.first_name = first if first.present?
        contact.last_name = last if last.present?
      elsif full.present?
        contact.name = full
      end
    end

    def header_value(row, *names)
      header = row.headers.compact.find { |item| names.include?(item.to_s.strip.downcase) }
      return if header.nil?

      row[header].to_s.strip.presence
    end

    def apply_import_attributes(contact, row)
      reserved = %w[phone phone_number number name first_name last_name firstname lastname tags source list username]
      row.headers.each do |header|
        next if header.blank? || reserved.include?(header.to_s.strip.downcase) || UserAttribute.reserved?(header)

        value = row[header].to_s.strip
        next if value.blank?

        definition = find_definition(header)
        record = contact.contact_attributes.find_or_initialize_by(key: definition.key)
        record.value = value
        record.save!
      end
    end

    def find_definition(header)
      cleaned = header.to_s.strip
      @project.contact_attribute_definitions.where("LOWER(key) = :q OR LOWER(label) = :q", q: cleaned.downcase).first ||
        ContactAttributeDefinition.find_or_create_for!(project: @project, key: cleaned, label: cleaned)
    end

    def record_consent(contact)
      source = Contact::OPT_IN_SOURCES.key?(contact.source) ? contact.source : "manual_entry"
      Consent.record!(
        project: @project,
        user: @user,
        phone_number: contact.phone_number,
        source: source,
        wording: "Imported from Contacts"
      )
    end
  end
end
