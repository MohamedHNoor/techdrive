class CreateLeads < ActiveRecord::Migration[8.1]
  def change
    # Enquiries from /contact, stored as leads (docs/database-schema.md §3).
    # Phase 2 columns only: the CRM features add assignment, the pipeline
    # position, archiving and conversion. There is no budget column (owner
    # decision, 2026-12-07) and no phone column until a feature writes one.
    create_table :leads, id: :uuid do |t|
      t.string :contact_name, null: false
      t.string :email, null: false
      t.string :company_name
      t.string :country, null: false
      t.references :service, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :service_label
      t.string :timeline
      t.text :description, null: false
      t.string :source, null: false
      t.string :stage, null: false, default: "new"
      t.datetime :consent_given_at
      t.string :consent_version
      t.inet :submitted_ip
      t.string :submitted_user_agent

      t.timestamps
    end
    add_index :leads, "lower(email)", name: "index_leads_on_lower_email"
    add_index :leads, :created_at

    add_check_constraint :leads, "country ~ '^[A-Z]{2}$'", name: "leads_country_check"
    add_check_constraint :leads, "timeline IN ('asap', '1_3_months', '3_6_months', 'flexible')", name: "leads_timeline_check"
    add_check_constraint :leads, "source IN ('website', 'referral', 'email', 'phone', 'social', 'other')", name: "leads_source_check"
    add_check_constraint :leads, "stage IN ('new', 'contacted', 'qualified', 'proposal_sent', 'negotiation', 'won', 'lost')",
                         name: "leads_stage_check"
    # A website enquiry is stored only with the visitor's consent (PRD §4.5).
    add_check_constraint :leads, "source <> 'website' OR (consent_given_at IS NOT NULL AND consent_version IS NOT NULL)",
                         name: "leads_website_consent_check"
  end
end
