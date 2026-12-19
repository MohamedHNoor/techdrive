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

ActiveRecord::Schema[8.1].define(version: 2026_12_18_090000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "action_text_rich_texts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.text "body"
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["record_type", "record_id", "name"], name: "index_action_text_rich_texts_uniqueness", unique: true
  end

  create_table "active_storage_attachments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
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

  create_table "active_storage_variant_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "audit_logs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "actor_id"
    t.string "actor_label", null: false
    t.string "action", null: false
    t.string "auditable_type"
    t.uuid "auditable_id"
    t.string "visibility", default: "internal", null: false
    t.jsonb "metadata", default: {}, null: false
    t.inet "ip_address"
    t.string "user_agent"
    t.string "request_id"
    t.datetime "created_at", null: false
    t.uuid "client_organization_id"
    t.index ["action"], name: "index_audit_logs_on_action"
    t.index ["actor_id", "created_at"], name: "index_audit_logs_on_actor_id_and_created_at"
    t.index ["auditable_type", "auditable_id", "created_at"], name: "idx_on_auditable_type_auditable_id_created_at_32105c5b9d"
    t.index ["client_organization_id", "created_at"], name: "index_audit_logs_on_client_organization_id_and_created_at"
    t.check_constraint "actor_label::text = ANY (ARRAY['user'::character varying, 'system'::character varying, 'stripe'::character varying, 'resend'::character varying, 'recipient'::character varying]::text[])", name: "audit_logs_actor_label_check"
    t.check_constraint "visibility::text = ANY (ARRAY['internal'::character varying, 'client'::character varying]::text[])", name: "audit_logs_visibility_check"
  end

  create_table "client_organizations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "country", null: false
    t.string "default_currency", null: false
    t.string "status", default: "active", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "billing_email"
    t.string "phone"
    t.string "address_line1"
    t.string "address_line2"
    t.string "city"
    t.string "region"
    t.string "postal_code"
    t.string "tax_identifier"
    t.text "notes"
    t.datetime "archived_at"
    t.index "lower((name)::text)", name: "index_client_organizations_on_lower_name"
    t.index ["status"], name: "index_client_organizations_on_status"
    t.check_constraint "(status::text = 'archived'::text) = (archived_at IS NOT NULL)", name: "client_organizations_archived_check"
    t.check_constraint "country::text ~ '^[A-Z]{2}$'::text", name: "client_organizations_country_check"
    t.check_constraint "default_currency::text = ANY (ARRAY['NZD'::character varying, 'USD'::character varying]::text[])", name: "client_organizations_default_currency_check"
    t.check_constraint "status::text = ANY (ARRAY['active'::character varying, 'inactive'::character varying, 'archived'::character varying]::text[])", name: "client_organizations_status_check"
  end

  create_table "document_sequences", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "document_type", null: false
    t.integer "year", null: false
    t.integer "last_value", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_type", "year"], name: "index_document_sequences_on_document_type_and_year", unique: true
    t.check_constraint "document_type::text = ANY (ARRAY['proposal'::character varying, 'invoice'::character varying, 'receipt'::character varying, 'credit_note'::character varying]::text[])", name: "document_sequences_document_type_check"
  end

  create_table "email_deliveries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "mailer", null: false
    t.string "action", null: false
    t.string "recipient", null: false
    t.string "subject"
    t.string "record_type"
    t.uuid "record_id"
    t.string "status", default: "queued", null: false
    t.string "provider_message_id"
    t.integer "attempts", default: 0, null: false
    t.datetime "sent_at"
    t.datetime "delivered_at"
    t.datetime "failed_at"
    t.string "error_class"
    t.string "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider_message_id"], name: "index_email_deliveries_on_provider_message_id", unique: true, where: "(provider_message_id IS NOT NULL)"
    t.index ["record_type", "record_id"], name: "index_email_deliveries_on_record"
    t.index ["status", "created_at"], name: "index_email_deliveries_on_status_and_created_at"
    t.check_constraint "attempts >= 0", name: "email_deliveries_attempts_check"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying, 'sent'::character varying, 'delivered'::character varying, 'bounced'::character varying, 'complained'::character varying, 'failed'::character varying]::text[])", name: "email_deliveries_status_check"
  end

  create_table "faqs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "question", null: false
    t.integer "position", null: false
    t.string "status", default: "draft", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["status", "position"], name: "index_faqs_on_status_and_position"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying]::text[])", name: "faqs_status_check"
  end

  create_table "follow_ups", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "lead_id", null: false
    t.uuid "assigned_to_id", null: false
    t.datetime "due_at", null: false
    t.string "note"
    t.datetime "completed_at"
    t.uuid "completed_by_id"
    t.datetime "reminder_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assigned_to_id", "completed_at", "due_at"], name: "index_follow_ups_on_assigned_to_id_and_completed_at_and_due_at"
    t.index ["completed_by_id"], name: "index_follow_ups_on_completed_by_id"
    t.index ["lead_id"], name: "index_follow_ups_on_lead_id"
    t.check_constraint "(completed_at IS NULL) = (completed_by_id IS NULL)", name: "follow_ups_completion_check"
  end

  create_table "lead_activities", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "lead_id", null: false
    t.uuid "actor_id"
    t.string "kind", null: false
    t.text "body"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_lead_activities_on_actor_id"
    t.index ["lead_id", "occurred_at"], name: "index_lead_activities_on_lead_id_and_occurred_at"
    t.check_constraint "kind::text = ANY (ARRAY['note'::character varying, 'call'::character varying, 'email'::character varying, 'meeting'::character varying, 'stage_change'::character varying, 'assignment'::character varying, 'proposal'::character varying, 'conversion'::character varying, 'system'::character varying]::text[])", name: "lead_activities_kind_check"
  end

  create_table "leads", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "contact_name", null: false
    t.string "email", null: false
    t.string "company_name"
    t.string "country", null: false
    t.uuid "service_id"
    t.string "service_label"
    t.string "timeline"
    t.text "description", null: false
    t.string "source", null: false
    t.string "stage", default: "new", null: false
    t.datetime "consent_given_at"
    t.string "consent_version"
    t.inet "submitted_ip"
    t.string "submitted_user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "lost_reason"
    t.datetime "archived_at"
    t.uuid "assigned_to_id"
    t.datetime "converted_at"
    t.uuid "converted_by_id"
    t.uuid "client_organization_id"
    t.index "lower((email)::text)", name: "index_leads_on_lower_email"
    t.index ["assigned_to_id", "stage"], name: "index_leads_on_assigned_to_id_and_stage"
    t.index ["client_organization_id"], name: "index_leads_on_client_organization_id"
    t.index ["converted_by_id"], name: "index_leads_on_converted_by_id"
    t.index ["created_at"], name: "index_leads_on_created_at"
    t.index ["service_id"], name: "index_leads_on_service_id"
    t.check_constraint "(stage::text = 'lost'::text) = (lost_reason IS NOT NULL)", name: "leads_lost_reason_check"
    t.check_constraint "converted_at IS NULL OR stage::text = 'won'::text AND client_organization_id IS NOT NULL AND converted_by_id IS NOT NULL", name: "leads_converted_check"
    t.check_constraint "country::text ~ '^[A-Z]{2}$'::text", name: "leads_country_check"
    t.check_constraint "source::text <> 'website'::text OR consent_given_at IS NOT NULL AND consent_version IS NOT NULL", name: "leads_website_consent_check"
    t.check_constraint "source::text = ANY (ARRAY['website'::character varying, 'referral'::character varying, 'email'::character varying, 'phone'::character varying, 'social'::character varying, 'other'::character varying]::text[])", name: "leads_source_check"
    t.check_constraint "stage::text = ANY (ARRAY['new'::character varying, 'contacted'::character varying, 'qualified'::character varying, 'proposal_sent'::character varying, 'negotiation'::character varying, 'won'::character varying, 'lost'::character varying]::text[])", name: "leads_stage_check"
    t.check_constraint "timeline::text = ANY (ARRAY['asap'::character varying, '1_3_months'::character varying, '3_6_months'::character varying, 'flexible'::character varying]::text[])", name: "leads_timeline_check"
  end

  create_table "media_assets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "title", null: false
    t.string "alt_text"
    t.boolean "decorative", default: false, null: false
    t.uuid "uploaded_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_media_assets_on_created_at"
    t.index ["uploaded_by_id"], name: "index_media_assets_on_uploaded_by_id"
  end

  create_table "navigation_links", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "location", null: false
    t.string "label", null: false
    t.string "url", null: false
    t.integer "position", null: false
    t.boolean "new_tab", default: false, null: false
    t.string "status", default: "draft", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["location", "position"], name: "index_navigation_links_on_location_and_position"
    t.check_constraint "location::text = 'header'::text", name: "navigation_links_location_check"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying]::text[])", name: "navigation_links_status_check"
  end

  create_table "notifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "recipient_id", null: false
    t.uuid "actor_id"
    t.string "event", null: false
    t.string "notifiable_type", null: false
    t.uuid "notifiable_id", null: false
    t.jsonb "params", default: {}, null: false
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_notifications_on_actor_id"
    t.index ["notifiable_type", "notifiable_id"], name: "index_notifications_on_notifiable_type_and_notifiable_id"
    t.index ["recipient_id", "read_at", "created_at"], name: "index_notifications_on_recipient_id_and_read_at_and_created_at"
    t.check_constraint "event::text = ANY (ARRAY['lead.assigned'::character varying, 'enquiry.received'::character varying, 'project.assigned'::character varying, 'message.created'::character varying, 'milestone.submitted'::character varying, 'milestone.approved'::character varying, 'change_request.submitted'::character varying, 'invoice.issued'::character varying, 'payment.received'::character varying, 'invoice.overdue'::character varying]::text[])", name: "notifications_event_check"
  end

  create_table "organization_memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "client_organization_id", null: false
    t.string "role", null: false
    t.boolean "billing_contact", default: false, null: false
    t.boolean "approver", default: false, null: false
    t.datetime "deactivated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "invited_by_id"
    t.index ["client_organization_id", "role"], name: "idx_on_client_organization_id_role_873c5d4191"
    t.index ["invited_by_id"], name: "index_organization_memberships_on_invited_by_id"
    t.index ["user_id", "client_organization_id"], name: "idx_on_user_id_client_organization_id_6c363ad9b0", unique: true
    t.check_constraint "role::text = ANY (ARRAY['owner'::character varying, 'collaborator'::character varying]::text[])", name: "organization_memberships_role_check"
  end

  create_table "page_sections", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "page_id", null: false
    t.string "kind", null: false
    t.integer "position", null: false
    t.string "status", default: "draft", null: false
    t.string "heading"
    t.string "subheading"
    t.string "cta_label"
    t.string "cta_url"
    t.string "secondary_cta_label"
    t.string "secondary_cta_url"
    t.uuid "media_asset_id"
    t.jsonb "items", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["media_asset_id"], name: "index_page_sections_on_media_asset_id"
    t.index ["page_id", "position"], name: "index_page_sections_on_page_id_and_position"
    t.check_constraint "kind::text = ANY (ARRAY['hero'::character varying, 'intro'::character varying, 'highlights'::character varying, 'services'::character varying, 'featured_portfolio'::character varying, 'process_steps'::character varying, 'reasons'::character varying, 'testimonials'::character varying, 'faqs'::character varying, 'cta'::character varying, 'text'::character varying]::text[])", name: "page_sections_kind_check"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying]::text[])", name: "page_sections_status_check"
  end

  create_table "pages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "slug", null: false
    t.string "title", null: false
    t.string "status", default: "draft", null: false
    t.datetime "published_at"
    t.string "seo_title"
    t.string "seo_description"
    t.boolean "system", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_pages_on_slug", unique: true
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying]::text[])", name: "pages_status_check"
  end

  create_table "proposal_acceptances", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "proposal_id", null: false
    t.string "decision", null: false
    t.string "signer_name", null: false
    t.string "signer_email", null: false
    t.text "reason"
    t.string "snapshot_digest", null: false
    t.inet "ip_address"
    t.string "user_agent"
    t.datetime "decided_at", null: false
    t.datetime "created_at", null: false
    t.index ["proposal_id"], name: "index_proposal_acceptances_on_proposal_id", unique: true
    t.check_constraint "decision::text = 'rejected'::text OR reason IS NULL", name: "proposal_acceptances_reason_check"
    t.check_constraint "decision::text = ANY (ARRAY['accepted'::character varying, 'rejected'::character varying]::text[])", name: "proposal_acceptances_decision_check"
  end

  create_table "proposal_items", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "proposal_id", null: false
    t.integer "position", null: false
    t.string "description", null: false
    t.decimal "quantity", precision: 10, scale: 2, null: false
    t.bigint "unit_amount_cents", null: false
    t.bigint "amount_cents", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["proposal_id", "position"], name: "index_proposal_items_on_proposal_id_and_position"
    t.check_constraint "quantity > 0::numeric", name: "proposal_items_quantity_check"
    t.check_constraint "unit_amount_cents >= 0", name: "proposal_items_unit_amount_cents_check"
  end

  create_table "proposal_milestones", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "proposal_id", null: false
    t.integer "position", null: false
    t.string "title", null: false
    t.text "description"
    t.date "due_on"
    t.integer "percentage_bps"
    t.bigint "amount_cents", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["proposal_id", "position"], name: "index_proposal_milestones_on_proposal_id_and_position"
    t.check_constraint "amount_cents >= 0", name: "proposal_milestones_amount_cents_check"
    t.check_constraint "percentage_bps >= 1 AND percentage_bps <= 10000", name: "proposal_milestones_percentage_bps_check"
  end

  create_table "proposals", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "lead_id"
    t.uuid "client_organization_id"
    t.string "title", null: false
    t.string "recipient_name", null: false
    t.string "recipient_email", null: false
    t.text "scope"
    t.text "deliverables"
    t.text "timeline"
    t.string "billing_model", null: false
    t.string "currency", null: false
    t.bigint "subtotal_cents", default: 0, null: false
    t.bigint "tax_cents", default: 0, null: false
    t.bigint "total_cents", default: 0, null: false
    t.integer "tax_rate_bps"
    t.string "tax_label"
    t.text "payment_terms"
    t.text "terms_and_conditions"
    t.date "expires_on"
    t.string "status", default: "draft", null: false
    t.uuid "created_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "number"
    t.datetime "issued_at"
    t.jsonb "snapshot"
    t.string "snapshot_digest"
    t.datetime "first_viewed_at"
    t.datetime "accepted_at"
    t.datetime "rejected_at"
    t.datetime "expired_at"
    t.uuid "revision_of_id"
    t.index ["client_organization_id"], name: "index_proposals_on_client_organization_id"
    t.index ["created_by_id"], name: "index_proposals_on_created_by_id"
    t.index ["lead_id"], name: "index_proposals_on_lead_id"
    t.index ["number"], name: "index_proposals_on_number", unique: true, where: "(number IS NOT NULL)"
    t.index ["revision_of_id"], name: "index_proposals_on_revision_of_id", unique: true
    t.check_constraint "billing_model::text = ANY (ARRAY['fixed_price'::character varying, 'milestone'::character varying, 'hourly'::character varying]::text[])", name: "proposals_billing_model_check"
    t.check_constraint "currency::text = ANY (ARRAY['NZD'::character varying, 'USD'::character varying]::text[])", name: "proposals_currency_check"
    t.check_constraint "lead_id IS NOT NULL OR client_organization_id IS NOT NULL", name: "proposals_party_check"
    t.check_constraint "revision_of_id IS NULL OR revision_of_id <> id", name: "proposals_revision_of_check"
    t.check_constraint "status::text <> 'accepted'::text OR accepted_at IS NOT NULL", name: "proposals_accepted_check"
    t.check_constraint "status::text <> 'expired'::text OR expired_at IS NOT NULL", name: "proposals_expired_check"
    t.check_constraint "status::text <> 'rejected'::text OR rejected_at IS NOT NULL", name: "proposals_rejected_check"
    t.check_constraint "status::text <> 'viewed'::text OR first_viewed_at IS NOT NULL", name: "proposals_viewed_check"
    t.check_constraint "status::text = 'draft'::text OR number IS NOT NULL AND issued_at IS NOT NULL AND snapshot IS NOT NULL AND snapshot_digest IS NOT NULL", name: "proposals_issued_check"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'sent'::character varying, 'viewed'::character varying, 'accepted'::character varying, 'rejected'::character varying, 'expired'::character varying]::text[])", name: "proposals_status_check"
    t.check_constraint "subtotal_cents >= 0 AND tax_cents >= 0 AND total_cents >= 0", name: "proposals_totals_check"
    t.check_constraint "tax_rate_bps >= 0 AND tax_rate_bps <= 10000", name: "proposals_tax_rate_bps_check"
  end

  create_table "services", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.string "summary", default: "", null: false
    t.string "image_alt"
    t.integer "position", null: false
    t.string "status", default: "draft", null: false
    t.datetime "published_at"
    t.string "seo_title"
    t.string "seo_description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_services_on_slug", unique: true
    t.index ["status", "position"], name: "index_services_on_status_and_position"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying]::text[])", name: "services_status_check"
  end

  create_table "sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "last_active_at", null: false
    t.string "mfa_code_digest"
    t.datetime "mfa_code_sent_at"
    t.integer "mfa_code_attempts", default: 0, null: false
    t.datetime "mfa_verified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "last_active_at"], name: "index_sessions_on_user_id_and_last_active_at"
  end

  create_table "site_settings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.boolean "singleton", default: true, null: false
    t.string "agency_name", null: false
    t.string "contact_email"
    t.string "phone"
    t.text "address"
    t.jsonb "social_links", default: [], null: false
    t.string "default_seo_title"
    t.string "default_seo_description"
    t.string "time_zone", default: "Pacific/Auckland", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["singleton"], name: "index_site_settings_on_singleton", unique: true
    t.check_constraint "singleton = true", name: "site_settings_singleton_check"
  end

  create_table "staff_memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "role", null: false
    t.string "job_title"
    t.boolean "can_manage_leads", default: false, null: false
    t.boolean "can_manage_content", default: false, null: false
    t.boolean "can_view_finance", default: false, null: false
    t.boolean "can_manage_finance", default: false, null: false
    t.datetime "deactivated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "can_access_support", default: false, null: false
    t.boolean "can_manage_projects", default: false, null: false
    t.boolean "can_approve_time", default: false, null: false
    t.boolean "can_view_reports", default: false, null: false
    t.index ["user_id"], name: "index_staff_memberships_on_user_id", unique: true
    t.check_constraint "NOT can_manage_finance OR can_view_finance", name: "staff_memberships_manage_finance_requires_view_finance"
    t.check_constraint "role::text = ANY (ARRAY['admin'::character varying, 'staff'::character varying, 'developer'::character varying, 'customer_support'::character varying, 'bookkeeper'::character varying]::text[])", name: "staff_memberships_role_check"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.string "name", null: false
    t.string "time_zone", default: "Pacific/Auckland", null: false
    t.datetime "invitation_sent_at"
    t.datetime "invitation_accepted_at"
    t.datetime "last_sign_in_at"
    t.datetime "deactivated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email_address)::text)", name: "index_users_on_lower_email_address", unique: true
    t.index ["email_address"], name: "index_users_on_email_address"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "audit_logs", "client_organizations"
  add_foreign_key "audit_logs", "users", column: "actor_id"
  add_foreign_key "follow_ups", "leads"
  add_foreign_key "follow_ups", "users", column: "assigned_to_id"
  add_foreign_key "follow_ups", "users", column: "completed_by_id"
  add_foreign_key "lead_activities", "leads"
  add_foreign_key "lead_activities", "users", column: "actor_id"
  add_foreign_key "leads", "client_organizations"
  add_foreign_key "leads", "services", on_delete: :nullify
  add_foreign_key "leads", "users", column: "assigned_to_id"
  add_foreign_key "leads", "users", column: "converted_by_id"
  add_foreign_key "media_assets", "users", column: "uploaded_by_id", on_delete: :restrict
  add_foreign_key "notifications", "users", column: "actor_id"
  add_foreign_key "notifications", "users", column: "recipient_id", on_delete: :cascade
  add_foreign_key "organization_memberships", "client_organizations"
  add_foreign_key "organization_memberships", "users"
  add_foreign_key "organization_memberships", "users", column: "invited_by_id"
  add_foreign_key "page_sections", "media_assets", on_delete: :restrict
  add_foreign_key "page_sections", "pages", on_delete: :cascade
  add_foreign_key "proposal_acceptances", "proposals"
  add_foreign_key "proposal_items", "proposals", on_delete: :cascade
  add_foreign_key "proposal_milestones", "proposals", on_delete: :cascade
  add_foreign_key "proposals", "client_organizations"
  add_foreign_key "proposals", "leads"
  add_foreign_key "proposals", "proposals", column: "revision_of_id"
  add_foreign_key "proposals", "users", column: "created_by_id"
  add_foreign_key "sessions", "users", on_delete: :cascade
  add_foreign_key "staff_memberships", "users"
end
