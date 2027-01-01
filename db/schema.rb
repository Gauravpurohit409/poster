# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2027_01_01_140000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "ad_referrals", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "contact_id", null: false
    t.string "source_id", null: false
    t.string "source_type", null: false
    t.string "headline"
    t.string "ctwa_clid"
    t.datetime "received_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contact_id"], name: "index_ad_referrals_on_contact_id"
    t.index ["project_id"], name: "index_ad_referrals_on_project_id"
    t.index ["received_at"], name: "index_ad_referrals_on_received_at"
  end

  create_table "ads", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "user_id"
    t.boolean "demo", default: false, null: false
    t.string "ref", null: false
    t.string "state", default: "creating", null: false
    t.string "name", null: false
    t.string "headline", null: false
    t.text "primary_text", null: false
    t.string "greeting", null: false
    t.string "prefilled_message", null: false
    t.string "special_ad_category", default: "NONE", null: false
    t.string "country", null: false
    t.string "city_key"
    t.string "city_name"
    t.integer "radius_km"
    t.integer "age_min", default: 18, null: false
    t.integer "age_max", default: 65, null: false
    t.string "gender", default: "all", null: false
    t.string "currency", null: false
    t.bigint "daily_budget_minor", null: false
    t.date "end_date", null: false
    t.datetime "end_at", null: false
    t.string "timezone_name", null: false
    t.string "dsa_payor"
    t.string "dsa_beneficiary"
    t.string "ad_account_id"
    t.string "page_id"
    t.string "instagram_user_id"
    t.string "phone_number_id"
    t.string "whatsapp_number"
    t.string "image_hash"
    t.string "meta_campaign_id"
    t.string "meta_adset_id"
    t.string "meta_creative_id"
    t.string "meta_ad_id"
    t.integer "create_attempt", default: 1, null: false
    t.string "create_step"
    t.datetime "claimed_at"
    t.string "effective_status"
    t.jsonb "review_feedback", default: [], null: false
    t.text "last_error"
    t.text "pause_error"
    t.datetime "previewed_at"
    t.datetime "published_at"
    t.datetime "paused_at"
    t.datetime "synced_at"
    t.bigint "impressions", default: 0, null: false
    t.bigint "reach", default: 0, null: false
    t.bigint "clicks", default: 0, null: false
    t.bigint "conversations", default: 0, null: false
    t.decimal "spend", precision: 16, scale: 2, default: "0.0", null: false
    t.datetime "results_synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id", "created_at"], name: "index_ads_on_project_id_and_created_at"
    t.index ["project_id"], name: "index_ads_on_project_id"
    t.index ["ref"], name: "index_ads_on_ref", unique: true
    t.index ["state", "synced_at"], name: "index_ads_on_state_and_synced_at"
    t.index ["user_id"], name: "index_ads_on_user_id"
  end

  create_table "ads_connections", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "connected_by_id"
    t.boolean "demo", default: false, null: false
    t.string "status", default: "pending_assets", null: false
    t.string "meta_user_id"
    t.string "client_business_id"
    t.text "access_token"
    t.datetime "token_expires_at"
    t.text "pending_access_token"
    t.jsonb "pending", default: {}, null: false
    t.string "ad_account_id"
    t.string "ad_account_name"
    t.string "page_id"
    t.string "page_name"
    t.string "instagram_user_id"
    t.string "instagram_username"
    t.string "currency"
    t.string "timezone_name"
    t.integer "account_status"
    t.boolean "payment_method", default: false, null: false
    t.bigint "min_daily_budget"
    t.string "dsa_payor"
    t.string "dsa_beneficiary"
    t.datetime "terms_accepted_at"
    t.bigint "terms_accepted_by_id"
    t.datetime "checked_at"
    t.datetime "throttled_until"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["connected_by_id"], name: "index_ads_connections_on_connected_by_id"
    t.index ["meta_user_id"], name: "index_ads_connections_on_meta_user_id"
    t.index ["project_id"], name: "index_ads_connections_on_project_id", unique: true
    t.index ["terms_accepted_by_id"], name: "index_ads_connections_on_terms_accepted_by_id"
  end

  create_table "campaign_recipients", force: :cascade do |t|
    t.bigint "campaign_id", null: false
    t.string "phone_number", null: false
    t.jsonb "parameters", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.string "message_id"
    t.string "error_code"
    t.text "error_message"
    t.datetime "sent_at"
    t.datetime "delivered_at"
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "variant"
    t.index ["campaign_id", "phone_number"], name: "index_campaign_recipients_on_campaign_id_and_phone_number", unique: true
    t.index ["campaign_id"], name: "index_campaign_recipients_on_campaign_id"
    t.index ["message_id"], name: "index_campaign_recipients_on_message_id"
  end

  create_table "campaigns", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "template_id", null: false
    t.string "name", null: false
    t.string "status", default: "draft", null: false
    t.jsonb "default_parameters", default: {}, null: false
    t.text "failure_reason"
    t.datetime "scheduled_at"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.integer "total_recipients", default: 0, null: false
    t.integer "sent_count", default: 0, null: false
    t.integer "delivered_count", default: 0, null: false
    t.integer "read_count", default: 0, null: false
    t.integer "failed_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "variant_template_id"
    t.string "media_url"
    t.string "audience_source", default: "paste", null: false
    t.jsonb "audience_config", default: {}, null: false
    t.text "consent_source_note"
    t.jsonb "invalid_numbers", default: [], null: false
    t.integer "duplicates_removed", default: 0, null: false
    t.integer "opted_out_excluded", default: 0, null: false
    t.bigint "project_id", null: false
    t.jsonb "parameter_mappings", default: {}, null: false
    t.index ["project_id"], name: "index_campaigns_on_project_id"
    t.index ["status"], name: "index_campaigns_on_status"
    t.index ["template_id"], name: "index_campaigns_on_template_id"
    t.index ["user_id", "created_at"], name: "index_campaigns_on_user_id_and_created_at"
    t.index ["user_id", "name"], name: "index_campaigns_on_user_id_and_name"
    t.index ["user_id"], name: "index_campaigns_on_user_id"
    t.index ["variant_template_id"], name: "index_campaigns_on_variant_template_id"
  end

  create_table "consents", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "phone_number"
    t.string "source", null: false
    t.text "wording", null: false
    t.datetime "consented_at", null: false
    t.datetime "revoked_at"
    t.string "revoked_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "project_id", null: false
    t.string "bsuid"
    t.index ["project_id", "bsuid"], name: "index_consents_on_project_id_and_bsuid", unique: true, where: "(bsuid IS NOT NULL)"
    t.index ["project_id", "phone_number"], name: "index_consents_on_project_id_and_phone_number", unique: true
    t.index ["project_id"], name: "index_consents_on_project_id"
    t.index ["user_id"], name: "index_consents_on_user_id"
    t.check_constraint "phone_number IS NOT NULL OR bsuid IS NOT NULL", name: "consents_phone_or_bsuid"
  end

  create_table "contact_attribute_definitions", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "key", null: false
    t.string "label", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "project_id, lower((key)::text)", name: "index_attribute_definitions_on_project_and_lower_key", unique: true
    t.index ["project_id"], name: "index_contact_attribute_definitions_on_project_id"
  end

  create_table "contact_attributes", force: :cascade do |t|
    t.bigint "contact_id", null: false
    t.string "key", null: false
    t.string "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contact_id", "key"], name: "index_contact_attributes_on_contact_id_and_key", unique: true
    t.index ["contact_id"], name: "index_contact_attributes_on_contact_id"
  end

  create_table "contact_lists", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "project_id", null: false
    t.index ["project_id", "name"], name: "index_contact_lists_on_project_id_and_name", unique: true
    t.index ["project_id"], name: "index_contact_lists_on_project_id"
    t.index ["user_id"], name: "index_contact_lists_on_user_id"
  end

  create_table "contact_tags", force: :cascade do |t|
    t.bigint "contact_id", null: false
    t.bigint "tag_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contact_id", "tag_id"], name: "index_contact_tags_on_contact_id_and_tag_id", unique: true
    t.index ["contact_id"], name: "index_contact_tags_on_contact_id"
    t.index ["tag_id"], name: "index_contact_tags_on_tag_id"
  end

  create_table "contacts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "phone_number"
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "source", default: "manual_entry", null: false
    t.datetime "blocked_at"
    t.datetime "last_seen_at"
    t.bigint "project_id", null: false
    t.string "first_name"
    t.string "last_name"
    t.string "bsuid"
    t.string "username"
    t.index ["project_id", "bsuid"], name: "index_contacts_on_project_id_and_bsuid", unique: true, where: "(bsuid IS NOT NULL)"
    t.index ["project_id", "phone_number"], name: "index_contacts_on_project_id_and_phone_number", unique: true
    t.index ["project_id"], name: "index_contacts_on_project_id"
    t.index ["user_id", "blocked_at"], name: "index_contacts_on_user_id_and_blocked_at"
    t.index ["user_id", "created_at"], name: "index_contacts_on_user_id_and_created_at"
    t.index ["user_id", "last_seen_at"], name: "index_contacts_on_user_id_and_last_seen_at"
    t.index ["user_id", "source"], name: "index_contacts_on_user_id_and_source"
    t.index ["user_id"], name: "index_contacts_on_user_id"
    t.check_constraint "phone_number IS NOT NULL OR bsuid IS NOT NULL", name: "contacts_phone_or_bsuid"
  end

  create_table "data_deletion_requests", force: :cascade do |t|
    t.string "confirmation_code", null: false
    t.string "meta_user_id"
    t.string "status", default: "completed", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["confirmation_code"], name: "index_data_deletion_requests_on_confirmation_code", unique: true
  end

  create_table "inbound_messages", force: :cascade do |t|
    t.bigint "whatsapp_account_id", null: false
    t.string "wa_message_id", null: false
    t.string "from_number"
    t.string "message_type", default: "text", null: false
    t.text "body"
    t.datetime "received_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "from_bsuid"
    t.index ["wa_message_id"], name: "index_inbound_messages_on_wa_message_id", unique: true
    t.index ["whatsapp_account_id", "from_bsuid"], name: "index_inbound_messages_on_whatsapp_account_id_and_from_bsuid"
    t.index ["whatsapp_account_id", "from_number"], name: "index_inbound_messages_on_whatsapp_account_id_and_from_number"
    t.index ["whatsapp_account_id", "received_at"], name: "index_inbound_messages_on_whatsapp_account_id_and_received_at"
    t.index ["whatsapp_account_id"], name: "index_inbound_messages_on_whatsapp_account_id"
    t.check_constraint "from_number IS NOT NULL OR from_bsuid IS NOT NULL", name: "inbound_messages_phone_or_bsuid"
  end

  create_table "list_members", force: :cascade do |t|
    t.bigint "contact_list_id", null: false
    t.bigint "contact_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contact_id"], name: "index_list_members_on_contact_id"
    t.index ["contact_list_id", "contact_id"], name: "index_list_members_on_contact_list_id_and_contact_id", unique: true
    t.index ["contact_list_id"], name: "index_list_members_on_contact_list_id"
  end

  create_table "marketing_suppressions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "phone_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "project_id", null: false
    t.index ["project_id", "phone_digest"], name: "index_marketing_suppressions_on_project_id_and_phone_digest", unique: true
    t.index ["project_id"], name: "index_marketing_suppressions_on_project_id"
    t.index ["user_id"], name: "index_marketing_suppressions_on_user_id"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "project_id", null: false
    t.string "role", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_memberships_on_project_id"
    t.index ["user_id", "project_id"], name: "index_memberships_on_user_id_and_project_id", unique: true
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "opt_settings", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.boolean "opt_out_reply_enabled", default: false, null: false
    t.boolean "opt_in_reply_enabled", default: false, null: false
    t.jsonb "opt_out_keywords", default: [], null: false
    t.jsonb "opt_in_keywords", default: [], null: false
    t.text "opt_out_reply"
    t.text "opt_in_reply"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_opt_settings_on_project_id", unique: true
  end

  create_table "outbound_messages", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "whatsapp_account_id", null: false
    t.bigint "user_id"
    t.string "to_number"
    t.text "body", null: false
    t.string "kind", default: "chat", null: false
    t.string "message_id"
    t.string "status", default: "sent", null: false
    t.string "error_message"
    t.datetime "sent_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "to_bsuid"
    t.index ["project_id"], name: "index_outbound_messages_on_project_id"
    t.index ["user_id"], name: "index_outbound_messages_on_user_id"
    t.index ["whatsapp_account_id", "to_bsuid"], name: "index_outbound_messages_on_whatsapp_account_id_and_to_bsuid"
    t.index ["whatsapp_account_id", "to_number", "sent_at"], name: "index_outbound_messages_on_account_number_sent"
    t.index ["whatsapp_account_id"], name: "index_outbound_messages_on_whatsapp_account_id"
    t.check_constraint "to_number IS NOT NULL OR to_bsuid IS NOT NULL", name: "outbound_messages_phone_or_bsuid"
  end

  create_table "project_invites", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "invited_by_id", null: false
    t.string "email", null: false
    t.string "role", null: false
    t.string "token", null: false
    t.datetime "accepted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invited_by_id"], name: "index_project_invites_on_invited_by_id"
    t.index ["project_id", "email"], name: "index_project_invites_on_project_id_and_email"
    t.index ["project_id"], name: "index_project_invites_on_project_id"
    t.index ["token"], name: "index_project_invites_on_token", unique: true
  end

  create_table "projects", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "tags", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "project_id", null: false
    t.index ["project_id", "name"], name: "index_tags_on_project_id_and_name", unique: true
    t.index ["project_id"], name: "index_tags_on_project_id"
    t.index ["user_id"], name: "index_tags_on_user_id"
  end

  create_table "templates", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "meta_template_id"
    t.string "name", null: false
    t.string "language", default: "en_US", null: false
    t.string "category", default: "UTILITY", null: false
    t.string "status", default: "draft", null: false
    t.string "header_text"
    t.text "body", null: false
    t.string "footer_text"
    t.jsonb "buttons", default: [], null: false
    t.jsonb "example_values", default: {}, null: false
    t.text "rejection_reason"
    t.datetime "submitted_at"
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "template_type", default: "TEXT", null: false
    t.string "header_format"
    t.string "sample_media_url"
    t.text "submission_error"
    t.bigint "project_id", null: false
    t.index ["meta_template_id"], name: "index_templates_on_meta_template_id"
    t.index ["project_id", "name", "language"], name: "index_templates_on_project_id_and_name_and_language", unique: true
    t.index ["project_id"], name: "index_templates_on_project_id"
    t.index ["status"], name: "index_templates_on_status"
    t.index ["template_type"], name: "index_templates_on_template_type"
    t.index ["user_id"], name: "index_templates_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.string "name", null: false
    t.string "company"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  create_table "webhook_events", force: :cascade do |t|
    t.string "event_type", null: false
    t.jsonb "payload", default: {}, null: false
    t.boolean "processed", default: false, null: false
    t.text "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "whatsapp_accounts", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "waba_id"
    t.string "phone_number_id"
    t.text "access_token"
    t.string "verify_token", null: false
    t.string "display_phone"
    t.boolean "demo_mode", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "business_name"
    t.string "quality_rating"
    t.string "messaging_limit"
    t.string "pin_phone_number_id"
    t.text "registration_pin"
    t.text "policy_notice"
    t.datetime "connected_at"
    t.boolean "restricted", default: false, null: false
    t.boolean "reconnect_required", default: false, null: false
    t.datetime "subscribed_at"
    t.bigint "project_id", null: false
    t.index ["phone_number_id"], name: "index_whatsapp_accounts_on_phone_number_id", unique: true
    t.index ["project_id"], name: "index_whatsapp_accounts_on_project_id", unique: true
    t.index ["waba_id"], name: "index_whatsapp_accounts_on_waba_id", unique: true
  end

  create_table "whatsapp_profiles", force: :cascade do |t|
    t.bigint "whatsapp_account_id", null: false
    t.string "about"
    t.string "address"
    t.text "description"
    t.string "email"
    t.jsonb "websites", default: [], null: false
    t.string "vertical"
    t.string "profile_picture_url"
    t.string "display_name"
    t.string "name_status"
    t.string "new_display_name"
    t.string "new_name_status"
    t.string "name_rejection_reason"
    t.string "name_registered_for"
    t.datetime "name_registered_at"
    t.string "username"
    t.string "username_status"
    t.string "username_context"
    t.jsonb "username_suggestions", default: [], null: false
    t.string "oba_status"
    t.text "oba_status_message"
    t.datetime "synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["whatsapp_account_id"], name: "index_whatsapp_profiles_on_whatsapp_account_id", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "ad_referrals", "contacts"
  add_foreign_key "ad_referrals", "projects"
  add_foreign_key "ads", "projects"
  add_foreign_key "ads", "users"
  add_foreign_key "ads_connections", "projects"
  add_foreign_key "ads_connections", "users", column: "connected_by_id"
  add_foreign_key "ads_connections", "users", column: "terms_accepted_by_id"
  add_foreign_key "campaign_recipients", "campaigns"
  add_foreign_key "campaigns", "projects"
  add_foreign_key "campaigns", "templates"
  add_foreign_key "campaigns", "templates", column: "variant_template_id"
  add_foreign_key "campaigns", "users"
  add_foreign_key "consents", "projects"
  add_foreign_key "consents", "users"
  add_foreign_key "contact_attribute_definitions", "projects"
  add_foreign_key "contact_attributes", "contacts"
  add_foreign_key "contact_lists", "projects"
  add_foreign_key "contact_lists", "users"
  add_foreign_key "contact_tags", "contacts"
  add_foreign_key "contact_tags", "tags"
  add_foreign_key "contacts", "projects"
  add_foreign_key "contacts", "users"
  add_foreign_key "inbound_messages", "whatsapp_accounts"
  add_foreign_key "list_members", "contact_lists"
  add_foreign_key "list_members", "contacts"
  add_foreign_key "marketing_suppressions", "projects"
  add_foreign_key "marketing_suppressions", "users"
  add_foreign_key "memberships", "projects"
  add_foreign_key "memberships", "users"
  add_foreign_key "opt_settings", "projects"
  add_foreign_key "outbound_messages", "projects"
  add_foreign_key "outbound_messages", "users"
  add_foreign_key "outbound_messages", "whatsapp_accounts"
  add_foreign_key "project_invites", "projects"
  add_foreign_key "project_invites", "users", column: "invited_by_id"
  add_foreign_key "tags", "projects"
  add_foreign_key "tags", "users"
  add_foreign_key "templates", "projects"
  add_foreign_key "templates", "users"
  add_foreign_key "whatsapp_accounts", "projects"
  add_foreign_key "whatsapp_accounts", "users"
  add_foreign_key "whatsapp_profiles", "whatsapp_accounts"
end
