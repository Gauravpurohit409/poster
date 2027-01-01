class MarketingSuppression < ApplicationRecord
  include ProjectScoped

  validates :phone_digest, presence: true, uniqueness: { scope: :project_id }

  def self.digest_for(phone_number)
    Digest::SHA256.hexdigest(PhoneNumbers.normalize(phone_number))
  end

  def self.record!(user: nil, project: nil, phone_number:)
    project, user = Consent.resolve_scope(user, project)
    find_or_create_by!(project: project, phone_digest: digest_for(phone_number)) do |record|
      record.user = user
    end
  end

  def self.suppressed?(user: nil, project: nil, phone_number:)
    project, = Consent.resolve_scope(user, project)
    exists?(project: project, phone_digest: digest_for(phone_number))
  end
end
