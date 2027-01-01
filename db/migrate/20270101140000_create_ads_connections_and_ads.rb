class CreateAdsConnectionsAndAds < ActiveRecord::Migration[8.0]
  def change
    create_table :ads_connections do |t|
      t.references :project, null: false, foreign_key: true, index: { unique: true }
      t.references :connected_by, foreign_key: { to_table: :users }
      t.boolean :demo, null: false, default: false
      t.string :status, null: false, default: "pending_assets"
      t.string :meta_user_id
      t.string :client_business_id
      t.text :access_token
      t.datetime :token_expires_at
      t.text :pending_access_token
      t.jsonb :pending, null: false, default: {}
      t.string :ad_account_id
      t.string :ad_account_name
      t.string :page_id
      t.string :page_name
      t.string :instagram_user_id
      t.string :instagram_username
      t.string :currency
      t.string :timezone_name
      t.integer :account_status
      t.boolean :payment_method, null: false, default: false
      t.bigint :min_daily_budget
      t.string :dsa_payor
      t.string :dsa_beneficiary
      t.datetime :terms_accepted_at
      t.references :terms_accepted_by, foreign_key: { to_table: :users }
      t.datetime :checked_at
      t.datetime :throttled_until
      t.timestamps
    end
    add_index :ads_connections, :meta_user_id

    create_table :ads do |t|
      t.references :project, null: false, foreign_key: true
      t.references :user, foreign_key: true
      t.boolean :demo, null: false, default: false
      t.string :ref, null: false
      t.string :state, null: false, default: "creating"

      t.string :name, null: false
      t.string :headline, null: false
      t.text :primary_text, null: false
      t.string :greeting, null: false
      t.string :prefilled_message, null: false
      t.string :special_ad_category, null: false, default: "NONE"
      t.string :country, null: false
      t.string :city_key
      t.string :city_name
      t.integer :radius_km
      t.integer :age_min, null: false, default: 18
      t.integer :age_max, null: false, default: 65
      t.string :gender, null: false, default: "all"
      t.string :currency, null: false
      t.bigint :daily_budget_minor, null: false
      t.date :end_date, null: false
      t.datetime :end_at, null: false
      t.string :timezone_name, null: false
      t.string :dsa_payor
      t.string :dsa_beneficiary

      t.string :ad_account_id
      t.string :page_id
      t.string :instagram_user_id
      t.string :phone_number_id
      t.string :whatsapp_number
      t.string :image_hash

      t.string :meta_campaign_id
      t.string :meta_adset_id
      t.string :meta_creative_id
      t.string :meta_ad_id
      t.integer :create_attempt, null: false, default: 1
      t.string :create_step
      t.datetime :claimed_at

      t.string :effective_status
      t.jsonb :review_feedback, null: false, default: []
      t.text :last_error
      t.text :pause_error
      t.datetime :previewed_at
      t.datetime :published_at
      t.datetime :paused_at
      t.datetime :synced_at

      t.bigint :impressions, null: false, default: 0
      t.bigint :reach, null: false, default: 0
      t.bigint :clicks, null: false, default: 0
      t.bigint :conversations, null: false, default: 0
      t.decimal :spend, precision: 16, scale: 2, null: false, default: 0
      t.datetime :results_synced_at
      t.timestamps
    end
    add_index :ads, :ref, unique: true
    add_index :ads, [ :project_id, :created_at ]
    add_index :ads, [ :state, :synced_at ]
  end
end
