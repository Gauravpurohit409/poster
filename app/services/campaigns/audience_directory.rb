module Campaigns
  # Contacts available to the campaign wizard.
  #
  # Today this reads the workspace directory that already exists on main:
  # opted-in consent rows, plus numbers seen on campaigns or replies.
  # When a Contact model lands, those records are merged in here.
  #
  # TAGS_AND_LISTS: tags, lists, and segments are the extension point.
  # `tag_options`, `list_options`, `from_tag`, and `from_list` are the only
  # methods the wizard should call. They return empty collections until those
  # models exist, so the Contacts source can grow without changing the wizard.
  class AudienceDirectory
    Entry = Struct.new(:phone, :name, :opted_in, :opted_out, :source, keyword_init: true)

    def initialize(user)
      @user = user
    end

    def entries
      @entries ||= build_entries
    end

    def opted_in_entries
      entries.select(&:opted_in)
    end

    def opted_in_phones
      opted_in_entries.map(&:phone)
    end

    def find(phone)
      entries_by_phone[PhoneNumbers.normalize(phone)]
    end

    def opted_in?(phone)
      find(phone)&.opted_in || false
    end

    def opted_out?(phone)
      number = PhoneNumbers.normalize(phone)
      entry = entries_by_phone[number]
      return true if entry&.opted_out
      MarketingSuppression.suppressed?(user: @user, phone_number: number)
    end

    def tag_options
      return [] unless tag_model?

      scope = @user.respond_to?(:tags) ? @user.tags : Tag.where(user_id: @user.id)
      scope.order(:name).map { |tag| option_for(tag) }
    end

    def list_options
      return [] unless list_model?

      scope = @user.respond_to?(:lists) ? @user.lists : List.where(user_id: @user.id)
      scope.order(:name).map { |list| option_for(list) }
    end

    def from_tag(tag_id)
      return [] if tag_id.blank? || !tag_model?

      phones_for_membership(:tag, tag_id)
    end

    def from_list(list_id)
      return [] if list_id.blank? || !list_model?

      phones_for_membership(:list, list_id)
    end

    def tags_and_lists_ready?
      tag_options.any? || list_options.any?
    end

    private

    def build_entries
      records = {}

      contact_rows.each do |contact|
        phone = PhoneNumbers.normalize(contact.phone_number)
        records[phone] = Entry.new(
          phone: phone,
          name: contact.try(:name).presence || contact.try(:display_name),
          opted_in: false,
          opted_out: false,
          source: "contact"
        )
      end

      @user.consents.find_each do |consent|
        phone = consent.phone_number
        current = records[phone] || Entry.new(phone: phone, name: nil, opted_in: false, opted_out: false, source: consent.source)
        current.opted_in = consent.active?
        current.opted_out = !consent.active?
        current.source = consent.source if current.source.blank? || current.source == "contact"
        records[phone] = current
      end

      extra_phones.each do |phone|
        records[phone] ||= Entry.new(phone: phone, name: nil, opted_in: false, opted_out: false, source: "seen")
      end

      records.each_value do |entry|
        entry.opted_out = true if MarketingSuppression.suppressed?(user: @user, phone_number: entry.phone)
        entry.opted_in = false if entry.opted_out
      end

      records.values.sort_by { |entry| [ entry.name.to_s.downcase, entry.phone ] }
    end

    def entries_by_phone
      @entries_by_phone ||= entries.index_by(&:phone)
    end

    def contact_rows
      return [] unless contact_model?

      @user.contacts.order(:phone_number)
    end

    def extra_phones
      inbound = @user.inbound_messages.distinct.pluck(:from_number)
      recipients = CampaignRecipient.joins(:campaign).where(campaigns: { user_id: @user.id }).distinct.pluck(:phone_number)
      (inbound + recipients).map { |phone| PhoneNumbers.normalize(phone) }.uniq
    end

    def contact_model?
      defined?(Contact) && Contact.table_exists?
    end

    def tag_model?
      defined?(Tag) && Tag.table_exists?
    end

    def list_model?
      defined?(List) && List.table_exists?
    end

    def option_for(record)
      { id: record.id, name: record.try(:name).presence || record.id.to_s, count: membership_count(record) }
    end

    def membership_count(record)
      return record.contacts.count if record.respond_to?(:contacts)
      return record.members.count if record.respond_to?(:members)

      0
    end

    def phones_for_membership(kind, id)
      record = membership_record(kind, id)
      return [] if record.nil?

      phones =
        if record.respond_to?(:contacts)
          record.contacts.map(&:phone_number)
        elsif record.respond_to?(:members)
          record.members.map { |member| member.try(:phone_number) || member.try(:contact)&.phone_number }
        else
          []
        end
      phones.map { |phone| PhoneNumbers.normalize(phone) }.select { |phone| PhoneNumbers.valid?(phone) }.uniq
    end

    def membership_record(kind, id)
      case kind
      when :tag
        tag_model? ? (@user.respond_to?(:tags) ? @user.tags.find_by(id: id) : Tag.find_by(id: id, user_id: @user.id)) : nil
      when :list
        list_model? ? (@user.respond_to?(:lists) ? @user.lists.find_by(id: id) : List.find_by(id: id, user_id: @user.id)) : nil
      end
    end
  end
end
