class CreateContactAttributes < ActiveRecord::Migration[8.0]
  def change
    create_table :contact_attributes do |t|
      t.references :contact, null: false, foreign_key: true
      t.string :key, null: false
      t.string :value
      t.timestamps
    end
    add_index :contact_attributes, [ :contact_id, :key ], unique: true
  end
end
