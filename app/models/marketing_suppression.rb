class MarketingSuppression < ApplicationRecord
  include ProjectScoped

  validates :phone_digest, presence: true, uniqueness: { scope: :project_id }

  def self.digest_for(phone_number)
    Digest::SHA256.hexdigest(PhoneNumbers.normalize(phone_number))
  end

  # phone_digest also holds the digest of a BSUID. A BSUID has letters and a
  # period, so it cannot collide with a digits-only phone number.
  def self.digests_for(phone_number: nil, bsuid: nil)
    [
      (digest_for(phone_number) if PhoneNumbers.normalize(phone_number).present?),
      (Digest::SHA256.hexdigest(bsuid) if bsuid.present?)
    ].compact
  end

  def self.record!(user: nil, project: nil, phone_number: nil, bsuid: nil)
    project, user = Consent.resolve_scope(user, project)
    digests_for(phone_number: phone_number, bsuid: bsuid).map do |digest|
      find_or_create_by!(project: project, phone_digest: digest) do |record|
        record.user = user
      end
    end
  end

  def self.suppressed?(user: nil, project: nil, phone_number: nil, bsuid: nil)
    project, = Consent.resolve_scope(user, project)
    exists?(project: project, phone_digest: digests_for(phone_number: phone_number, bsuid: bsuid))
  end
end
