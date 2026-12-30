module Profiles
  module UsernameRules
    FORMAT = /\A[a-zA-Z0-9._]{3,35}\z/
    DOMAIN_ENDINGS = %w[com org net int edu gov mil arpa html htm txt xml].freeze

    module_function

    def errors(value)
      name = value.to_s.strip
      problems = []
      problems << "must be 3 to 35 characters" unless name.length.between?(3, 35)
      problems << "may only use English letters, digits, periods, and underscores" unless name.match?(FORMAT)
      problems << "must contain at least one English letter" unless name.match?(/[a-zA-Z]/)
      problems << "must not start or end with a period" if name.start_with?(".") || name.end_with?(".")
      problems << "must not contain two periods in a row" if name.include?("..")
      problems << "must not start with www." if name.downcase.start_with?("www.")
      ending = name.downcase.split(".").last
      problems << "must not end with a domain such as .com" if name.include?(".") && DOMAIN_ENDINGS.include?(ending)
      problems.uniq
    end

    def valid?(value)
      errors(value).empty?
    end
  end
end
