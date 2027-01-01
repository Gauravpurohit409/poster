module Campaigns
  # Contacts available to the campaign wizard.
  #
  # Reads Contact records, names, tags, and lists from the workspace directory,
  # then merges consent and previously seen numbers. Opted-out and blocked
  # contacts stay out of sendable audiences.
  class AudienceDirectory
    Entry = Struct.new(:phone, :name, :opted_in, :opted_out, :blocked, :source, keyword_init: true)

    def initialize(user = nil, project: nil)
      @project = Project.resolve_scope(user: user, project: project)
      @user = user || @project&.owner
    end

    def entries
      @entries ||= build_entries
    end

    def opted_in_entries
      entries.select { |entry| entry.opted_in && !entry.blocked && !entry.opted_out }
    end

    def sendable_entries
      entries.select { |entry| !entry.blocked && !entry.opted_out }
    end

    def opted_in_phones
      opted_in_entries.map(&:phone)
    end

    def find(phone)
      entries_by_phone[PhoneNumbers.normalize(phone)]
    end

    def opted_in?(phone)
      entry = find(phone)
      entry&.opted_in && !entry.blocked && !entry.opted_out
    end

    def opted_out?(phone)
      Contacts::Sendable.excluded?(project: @project, phone_number: phone)
    end

    def tag_options
      return [] unless tag_model?

      @project.tags.order(:name).map { |tag| option_for(tag) }
    end

    def list_options
      return [] unless list_model?

      @project.contact_lists.order(:name).map { |list| option_for(list) }
    end

    def from_tag(tag_id)
      return [] if tag_id.blank? || !tag_model?

      tag = @project.tags.find_by(id: tag_id)
      phones_for(tag)
    end

    def from_list(list_id)
      return [] if list_id.blank? || !list_model?

      list = @project.contact_lists.find_by(id: list_id)
      phones_for(list)
    end

    def tags_and_lists_ready?
      tag_options.any? || list_options.any?
    end

    private

    def build_entries
      records = {}

      contact_rows.each do |contact|
        phone = PhoneNumbers.normalize(contact.phone_number)
        next if phone.blank?

        records[phone] = Entry.new(
          phone: phone,
          name: contact.name.presence || contact.display_name,
          opted_in: contact.opted_in?,
          opted_out: contact.opted_out?,
          blocked: contact.blocked?,
          source: "contact"
        )
      end

      @project.consents.where.not(phone_number: nil).find_each do |consent|
        phone = consent.phone_number
        current = records[phone] || Entry.new(phone: phone, name: nil, opted_in: false, opted_out: false, blocked: false, source: consent.source)
        current.opted_in = consent.active?
        current.opted_out = !consent.active? || current.opted_out
        current.source = consent.source if current.source.blank? || current.source == "contact"
        records[phone] = current
      end

      extra_phones.each do |phone|
        records[phone] ||= Entry.new(phone: phone, name: nil, opted_in: false, opted_out: false, blocked: false, source: "seen")
      end

      records.each_value do |entry|
        entry.opted_out = true if Contacts::Sendable.excluded?(project: @project, phone_number: entry.phone)
        entry.opted_in = false if entry.opted_out || entry.blocked
      end

      records.values.sort_by { |entry| [ entry.name.to_s.downcase, entry.phone ] }
    end

    def entries_by_phone
      @entries_by_phone ||= entries.index_by(&:phone)
    end

    def contact_rows
      return [] unless contact_model?

      @project.contacts.where.not(phone_number: nil).order(:phone_number)
    end

    def extra_phones
      inbound = @project.inbound_messages.where.not(from_number: nil).distinct.pluck(:from_number)
      recipients = CampaignRecipient.joins(:campaign).where(campaigns: { project_id: @project.id }).distinct.pluck(:phone_number)
      (inbound + recipients).map { |phone| PhoneNumbers.normalize(phone) }.uniq
    end

    def contact_model?
      defined?(Contact) && Contact.table_exists?
    end

    def tag_model?
      defined?(Tag) && Tag.table_exists?
    end

    def list_model?
      defined?(ContactList) && ContactList.table_exists?
    end

    def option_for(record)
      { id: record.id, name: record.name.presence || record.id.to_s, count: record.contacts.where.not(phone_number: nil).count }
    end

    def phones_for(record)
      return [] if record.nil?

      record.contacts.map { |contact| PhoneNumbers.normalize(contact.phone_number) }
            .select { |phone| PhoneNumbers.valid?(phone) }
            .uniq
    end
  end
end
