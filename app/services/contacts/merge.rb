module Contacts
  # Folds one contact into another once Meta shows they are the same person, for
  # example a username lead whose phone number later arrives.
  module Merge
    module_function

    def call(from:, into:)
      Contact.transaction do
        from.ad_referrals.update_all(contact_id: into.id)
        from.contact_tags.each { |row| into.contact_tags.find_or_create_by!(tag_id: row.tag_id) }
        from.list_members.each { |row| into.list_members.find_or_create_by!(contact_list_id: row.contact_list_id) }
        from.contact_attributes.each do |attribute|
          into.contact_attributes.create_with(value: attribute.value).find_or_create_by!(key: attribute.key)
        end

        into.blocked_at ||= from.blocked_at
        into.last_seen_at = [ into.last_seen_at, from.last_seen_at ].compact.max
        into.username ||= from.username
        into.fill_name_from_profile(from.composed_name || from.name)
        into.bsuid ||= from.bsuid

        from.reload.destroy!
        into.save!
      end
      into
    end
  end
end
