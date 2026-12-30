class CreateContactListsAndMembers < ActiveRecord::Migration[8.0]
  def change
    create_table :contact_lists do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      t.timestamps
    end
    add_index :contact_lists, [ :user_id, :name ], unique: true

    create_table :list_members do |t|
      t.references :contact_list, null: false, foreign_key: true
      t.references :contact, null: false, foreign_key: true
      t.timestamps
    end
    add_index :list_members, [ :contact_list_id, :contact_id ], unique: true
  end
end
