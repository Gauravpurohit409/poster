class AddCampaignListIndexes < ActiveRecord::Migration[8.0]
  def change
    add_index :campaigns, [ :user_id, :created_at ]
    add_index :campaigns, [ :user_id, :name ]
    add_index :inbound_messages, [ :whatsapp_account_id, :from_number ]
  end
end
