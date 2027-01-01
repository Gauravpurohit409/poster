module Campaigns
  class AudienceExclusion
    Result = Struct.new(:kept, :excluded, keyword_init: true)

    def self.call(rows:, user: nil, project: nil)
      kept = []
      excluded = []
      Array(rows).each do |row|
        phone = row.respond_to?(:phone) ? row.phone : row
        if Contacts::Sendable.excluded?(user: user, project: project, phone_number: phone)
          excluded << row
        else
          kept << row
        end
      end
      Result.new(kept: kept, excluded: excluded)
    end
  end
end
