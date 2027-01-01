class SupportUsernameLeadsAndAdReferrals < ActiveRecord::Migration[8.0]
  # Meta can leave out a person's phone number and send only their business-scoped
  # user id (BSUID), so every place that stored a number now accepts either.
  def change
    add_column :contacts, :bsuid, :string
    add_column :contacts, :username, :string
    change_column_null :contacts, :phone_number, true
    add_index :contacts, %i[project_id bsuid], unique: true, where: "bsuid IS NOT NULL"
    add_check_constraint :contacts, "phone_number IS NOT NULL OR bsuid IS NOT NULL", name: "contacts_phone_or_bsuid"

    add_column :consents, :bsuid, :string
    change_column_null :consents, :phone_number, true
    add_index :consents, %i[project_id bsuid], unique: true, where: "bsuid IS NOT NULL"
    add_check_constraint :consents, "phone_number IS NOT NULL OR bsuid IS NOT NULL", name: "consents_phone_or_bsuid"

    add_column :inbound_messages, :from_bsuid, :string
    change_column_null :inbound_messages, :from_number, true
    add_index :inbound_messages, %i[whatsapp_account_id from_bsuid]
    add_check_constraint :inbound_messages, "from_number IS NOT NULL OR from_bsuid IS NOT NULL", name: "inbound_messages_phone_or_bsuid"

    add_column :outbound_messages, :to_bsuid, :string
    change_column_null :outbound_messages, :to_number, true
    add_index :outbound_messages, %i[whatsapp_account_id to_bsuid]
    add_check_constraint :outbound_messages, "to_number IS NOT NULL OR to_bsuid IS NOT NULL", name: "outbound_messages_phone_or_bsuid"

    create_table :ad_referrals do |t|
      t.references :project, null: false, foreign_key: true
      t.references :contact, null: false, foreign_key: true
      t.string :source_id, null: false
      t.string :source_type, null: false
      t.string :headline
      t.string :ctwa_clid
      t.datetime :received_at, null: false
      t.timestamps
    end
    add_index :ad_referrals, :received_at
  end
end
