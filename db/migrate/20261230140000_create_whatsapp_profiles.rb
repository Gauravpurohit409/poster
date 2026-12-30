class CreateWhatsappProfiles < ActiveRecord::Migration[8.0]
  def change
    create_table :whatsapp_profiles do |t|
      t.references :whatsapp_account, null: false, foreign_key: true, index: { unique: true }
      t.string :about
      t.string :address
      t.text :description
      t.string :email
      t.jsonb :websites, default: [], null: false
      t.string :vertical
      t.string :profile_picture_url
      t.string :display_name
      t.string :name_status
      t.string :new_display_name
      t.string :new_name_status
      t.string :name_rejection_reason
      t.string :name_registered_for
      t.datetime :name_registered_at
      t.string :username
      t.string :username_status
      t.string :username_context
      t.jsonb :username_suggestions, default: [], null: false
      t.string :oba_status
      t.text :oba_status_message
      t.datetime :synced_at
      t.timestamps
    end
  end
end
