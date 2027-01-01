class AddFirstAndLastNameToContacts < ActiveRecord::Migration[8.0]
  def up
    add_column :contacts, :first_name, :string
    add_column :contacts, :last_name, :string

    execute <<~SQL.squish
      UPDATE contacts
      SET first_name = NULLIF(split_part(btrim(name), ' ', 1), ''),
          last_name = NULLIF(btrim(substr(btrim(name), length(split_part(btrim(name), ' ', 1)) + 1)), '')
      WHERE name IS NOT NULL AND btrim(name) <> ''
    SQL
  end

  def down
    remove_column :contacts, :first_name
    remove_column :contacts, :last_name
  end
end
