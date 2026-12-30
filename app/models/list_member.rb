class ListMember < ApplicationRecord
  belongs_to :contact_list
  belongs_to :contact

  validates :contact_id, uniqueness: { scope: :contact_list_id }
end
