require "csv"

module Contacts
  class Importer
    Result = Struct.new(:created, :updated, :errors, keyword_init: true)

    def self.call(user:, file:, list: nil)
      new(user: user, file: file, list: list).call
    end

    def initialize(user:, file:, list:)
      @user = user
      @file = file
      @list = list
    end

    def call
      created = 0
      updated = 0
      errors = []
      return Result.new(created: 0, updated: 0, errors: [ "Choose a CSV file" ]) unless @file.respond_to?(:read)

      table = CSV.parse(@file.read.to_s.sub("\uFEFF", ""), headers: true, skip_blanks: true)
      phone_header = table.headers.compact.find { |header| header.to_s.strip.casecmp("phone").zero? || header.to_s.strip.casecmp("phone_number").zero? }
      if phone_header.nil?
        return Result.new(created: 0, updated: 0, errors: [ "The CSV needs a phone column" ])
      end

      table.each_with_index do |row, index|
        phone = PhoneNumbers.normalize(row[phone_header])
        unless PhoneNumbers.valid?(phone)
          errors << "Row #{index + 2}: #{row[phone_header]} is not a phone number with a country code"
          next
        end

        contact = @user.contacts.find_or_initialize_by(phone_number: phone)
        new_record = contact.new_record?
        contact.name = row["name"].to_s.strip.presence || contact.name
        source = normalize_source(row["source"])
        contact.source = source if source.present? || new_record
        contact.source = "manual_entry" if contact.source.blank?
        contact.save!

        contact.apply_tag_names!(row["tags"]) if row["tags"].present?
        contact.apply_attribute_pairs!(attribute_pairs_from(row))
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

      @user.contact_lists.where("LOWER(name) = ?", cleaned.downcase).first || @user.contact_lists.create!(name: cleaned)
    end

    def attribute_pairs_from(row)
      reserved = %w[phone phone_number name tags source list]
      row.headers.filter_map do |header|
        next if header.blank? || reserved.include?(header.to_s.strip.downcase)

        value = row[header].to_s.strip
        next if value.blank?

        "#{header.to_s.strip}=#{value}"
      end.join("\n")
    end

    def record_consent(contact)
      source = Contact::OPT_IN_SOURCES.key?(contact.source) ? contact.source : "manual_entry"
      Consent.record!(
        user: @user,
        phone_number: contact.phone_number,
        source: source,
        wording: "Imported from Contacts"
      )
    end
  end
end
