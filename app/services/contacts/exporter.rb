require "csv"

module Contacts
  class Exporter
    def self.call(contacts:)
      new(contacts: contacts).call
    end

    def initialize(contacts:)
      @contacts = contacts
    end

    def call
      CSV.generate do |csv|
        csv << %w[name phone source status last_seen tags lists attributes blocked]
        @contacts.each do |contact|
          csv << [
            contact.name,
            contact.phone_number,
            contact.source_label,
            contact.status_label,
            contact.last_seen_at&.iso8601,
            contact.tags.map(&:name).join(", "),
            contact.contact_lists.map(&:name).join(", "),
            contact.contact_attributes.map { |attribute| "#{attribute.key}=#{attribute.value}" }.join("; "),
            contact.blocked? ? "yes" : "no"
          ]
        end
      end
    end
  end
end
