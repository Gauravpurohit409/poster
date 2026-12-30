class AddAudienceFieldsToContacts < ActiveRecord::Migration[8.0]
  def change
    add_column :contacts, :source, :string, null: false, default: "manual_entry"
    add_column :contacts, :blocked_at, :datetime
    add_column :contacts, :last_seen_at, :datetime

    add_index :contacts, [ :user_id, :created_at ]
    add_index :contacts, [ :user_id, :last_seen_at ]
    add_index :contacts, [ :user_id, :blocked_at ]
    add_index :contacts, [ :user_id, :source ]
  end
end
