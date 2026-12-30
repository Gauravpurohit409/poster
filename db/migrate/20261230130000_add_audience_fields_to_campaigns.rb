class AddAudienceFieldsToCampaigns < ActiveRecord::Migration[8.0]
  def change
    add_column :campaigns, :audience_source, :string, default: "paste", null: false
    add_column :campaigns, :audience_config, :jsonb, default: {}, null: false
    add_column :campaigns, :consent_source_note, :text
    add_column :campaigns, :invalid_numbers, :jsonb, default: [], null: false
    add_column :campaigns, :duplicates_removed, :integer, default: 0, null: false
    add_column :campaigns, :opted_out_excluded, :integer, default: 0, null: false
  end
end
