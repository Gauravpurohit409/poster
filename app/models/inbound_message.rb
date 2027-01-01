class InboundMessage < ApplicationRecord
  include WhatsappIdentified
  identified_by phone: :from_number, bsuid: :from_bsuid

  belongs_to :whatsapp_account

  validates :wa_message_id, :received_at, presence: true
  validates :wa_message_id, uniqueness: true
end
