module Campaigns
  class ParameterResolver
    def self.call(campaign:, phone:, csv_parameters: {})
      new(campaign: campaign, phone: phone, csv_parameters: csv_parameters).call
    end

    def initialize(campaign:, phone:, csv_parameters:)
      @campaign = campaign
      @phone = phone
      @csv_parameters = csv_parameters.to_h.stringify_keys
      @contact = Contact.find_by(project_id: campaign.project_id, phone_number: PhoneNumbers.normalize(phone))
    end

    def call
      keys = @campaign.template&.required_parameter_keys || []
      keys.index_with { |key| value_for(key) }.compact_blank
    end

    private

    def value_for(key)
      csv = @csv_parameters[key].to_s.strip
      return csv if csv.present?

      mapping = @campaign.parameter_mappings.to_h.stringify_keys[key].to_h.stringify_keys
      mapped = mapped_value(mapping["source"])
      return mapped if mapped.present?

      fallback = mapping["fallback"].presence || @campaign.default_parameters.to_h.stringify_keys[key]
      fallback.to_s.strip.presence
    end

    def mapped_value(source)
      return if source.blank? || source == "fixed" || @contact.nil?

      case source
      when "name" then @contact.composed_name.presence || @contact.name
      when "first_name" then @contact.first_name
      when "last_name" then @contact.last_name
      when "number", "phone_number" then @contact.phone_number
      when /\Aattribute:(.+)\z/
        @contact.attribute_value(Regexp.last_match(1))
      end.to_s.strip.presence
    end
  end
end
