class UserAttribute
  BUILTIN = [
    { key: "first_name", label: "First name", source: "first_name" },
    { key: "last_name", label: "Last name", source: "last_name" },
    { key: "number", label: "Number", source: "number" }
  ].freeze

  RESERVED_KEYS = %w[first_name last_name number name phone phone_number].freeze

  def self.token(key)
    "{$#{key}}"
  end

  def self.reserved?(key)
    RESERVED_KEYS.include?(key.to_s.strip.downcase)
  end

  def self.catalog(project)
    custom = project.contact_attribute_definitions.order(:position, :id).map do |definition|
      { key: definition.key, label: definition.label, source: "attribute:#{definition.key}", builtin: false }
    end
    BUILTIN.map { |item| item.merge(builtin: true) } + custom
  end

  def self.mapping_options(project)
    catalog(project).map { |item| [ token(item[:key]), item[:source] ] }
  end

  def self.source_token(source)
    value = source.to_s
    return if value.blank? || value == "fixed"
    return token("first_name") if value == "name"
    return token("number") if %w[number phone_number].include?(value)
    return token(value) if %w[first_name last_name].include?(value)
    return token(value.delete_prefix("attribute:")) if value.start_with?("attribute:")

    nil
  end

  def self.default_source_for(parameter_key)
    parameter_key.to_s.end_with?("_1") ? "first_name" : "fixed"
  end
end
