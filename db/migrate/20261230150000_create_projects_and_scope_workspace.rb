class CreateProjectsAndScopeWorkspace < ActiveRecord::Migration[8.0]
  WORKSPACE_TABLES = %w[
    campaigns consents contact_lists contacts marketing_suppressions tags templates whatsapp_accounts
  ].freeze

  def up
    create_table :projects do |t|
      t.string :name, null: false
      t.timestamps
    end

    create_table :memberships do |t|
      t.references :user, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.string :role, null: false
      t.timestamps
    end
    add_index :memberships, [ :user_id, :project_id ], unique: true

    create_table :project_invites do |t|
      t.references :project, null: false, foreign_key: true
      t.references :invited_by, null: false, foreign_key: { to_table: :users }
      t.string :email, null: false
      t.string :role, null: false
      t.string :token, null: false
      t.datetime :accepted_at
      t.timestamps
    end
    add_index :project_invites, :token, unique: true
    add_index :project_invites, [ :project_id, :email ]

    create_table :opt_settings do |t|
      t.references :project, null: false, foreign_key: true, index: { unique: true }
      t.boolean :opt_out_reply_enabled, null: false, default: false
      t.boolean :opt_in_reply_enabled, null: false, default: false
      t.jsonb :opt_out_keywords, null: false, default: []
      t.jsonb :opt_in_keywords, null: false, default: []
      t.text :opt_out_reply
      t.text :opt_in_reply
      t.timestamps
    end

    create_table :contact_attribute_definitions do |t|
      t.references :project, null: false, foreign_key: true
      t.string :key, null: false
      t.string :label, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :contact_attribute_definitions, "project_id, lower(key)", unique: true, name: "index_attribute_definitions_on_project_and_lower_key"

    create_table :outbound_messages do |t|
      t.references :project, null: false, foreign_key: true
      t.references :whatsapp_account, null: false, foreign_key: true
      t.references :user, foreign_key: true
      t.string :to_number, null: false
      t.text :body, null: false
      t.string :kind, null: false, default: "chat"
      t.string :message_id
      t.string :status, null: false, default: "sent"
      t.string :error_message
      t.datetime :sent_at, null: false
      t.timestamps
    end
    add_index :outbound_messages, [ :whatsapp_account_id, :to_number, :sent_at ], name: "index_outbound_messages_on_account_number_sent"

    WORKSPACE_TABLES.each do |table|
      add_reference table, :project, foreign_key: true, index: true
    end

    add_column :campaigns, :parameter_mappings, :jsonb, null: false, default: {}

    backfill_projects

    WORKSPACE_TABLES.each do |table|
      leftover = select_value("SELECT COUNT(*) FROM #{table} WHERE project_id IS NULL").to_i
      raise "Backfill left #{leftover} #{table} rows without a project" if leftover.positive?

      change_column_null table, :project_id, false
    end

    swap_unique_indexes
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def backfill_projects
    say_with_time "Backfill one project per existing user" do
      # One project per existing user. Existing rows keep their user_id and gain
      # the project created for that same user. No contact, consent, or campaign row is deleted.
      select_all("SELECT id, name, company FROM users ORDER BY id").each do |row|
        user_id = row["id"].to_i
        project_name = row["company"].to_s.strip.presence || row["name"].to_s.strip.presence || "Project"
        project_id = insert_project(project_name)
        execute <<~SQL.squish
          INSERT INTO memberships (user_id, project_id, role, created_at, updated_at)
          VALUES (#{user_id}, #{project_id}, 'owner', NOW(), NOW())
        SQL
        WORKSPACE_TABLES.each do |table|
          execute <<~SQL.squish
            UPDATE #{table}
            SET project_id = #{project_id}
            WHERE user_id = #{user_id} AND project_id IS NULL
          SQL
        end
        execute <<~SQL.squish
          INSERT INTO opt_settings (
            project_id, opt_out_reply_enabled, opt_in_reply_enabled,
            opt_out_keywords, opt_in_keywords, opt_out_reply, opt_in_reply,
            created_at, updated_at
          ) VALUES (
            #{project_id}, FALSE, FALSE,
            '["stop","stop all","unsubscribe","cancel","end","quit","opt out","optout"]'::jsonb,
            '["start","unstop","subscribe"]'::jsonb,
            'You have been opted out and will not receive further messages. Reply START to opt back in.',
            'You are opted in again. Reply STOP to opt out.',
            NOW(), NOW()
          )
        SQL
      end
    end
  end

  def insert_project(name)
    quoted = connection.quote(name.to_s.first(120))
    select_value("INSERT INTO projects (name, created_at, updated_at) VALUES (#{quoted}, NOW(), NOW()) RETURNING id").to_i
  end

  def swap_unique_indexes
    remove_index :whatsapp_accounts, :user_id if index_exists?(:whatsapp_accounts, :user_id)
    remove_index :whatsapp_accounts, :project_id if index_exists?(:whatsapp_accounts, :project_id)
    add_index :whatsapp_accounts, :project_id, unique: true

    remove_index :contacts, name: "index_contacts_on_user_id_and_phone_number" if index_exists?(:contacts, [ :user_id, :phone_number ])
    add_index :contacts, [ :project_id, :phone_number ], unique: true

    remove_index :consents, name: "index_consents_on_user_id_and_phone_number" if index_exists?(:consents, [ :user_id, :phone_number ])
    add_index :consents, [ :project_id, :phone_number ], unique: true

    remove_index :tags, name: "index_tags_on_user_id_and_name" if index_exists?(:tags, [ :user_id, :name ])
    add_index :tags, [ :project_id, :name ], unique: true

    remove_index :contact_lists, name: "index_contact_lists_on_user_id_and_name" if index_exists?(:contact_lists, [ :user_id, :name ])
    add_index :contact_lists, [ :project_id, :name ], unique: true

    remove_index :templates, name: "index_templates_on_user_id_and_name_and_language" if index_exists?(:templates, [ :user_id, :name, :language ])
    add_index :templates, [ :project_id, :name, :language ], unique: true

    remove_index :marketing_suppressions, name: "index_marketing_suppressions_on_user_id_and_phone_digest" if index_exists?(:marketing_suppressions, [ :user_id, :phone_digest ])
    add_index :marketing_suppressions, [ :project_id, :phone_digest ], unique: true
  end
end
