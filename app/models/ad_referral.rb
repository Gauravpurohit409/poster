# Which Click-to-WhatsApp ad or post a person came from. Kept apart from inbound
# messages, which are purged much sooner.
class AdReferral < ApplicationRecord
  SOURCE_TYPES = %w[ad post].freeze

  belongs_to :project
  belongs_to :contact

  validates :source_id, :received_at, presence: true
  validates :source_type, inclusion: { in: SOURCE_TYPES }
end
