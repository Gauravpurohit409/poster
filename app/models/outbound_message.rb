class OutboundMessage < ApplicationRecord
  KINDS = %w[chat opt_out_confirmation opt_in_confirmation].freeze

  include WhatsappIdentified
  identified_by phone: :to_number, bsuid: :to_bsuid

  belongs_to :project
  belongs_to :whatsapp_account
  belongs_to :user, optional: true

  validates :body, :sent_at, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :body, length: { maximum: 1024 }
end
