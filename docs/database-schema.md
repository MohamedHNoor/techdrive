# Database Schema

PostgreSQL schema plan for TechDrive: tables, columns, associations,
constraints, indexes, ERD and migration order. Decisions referenced by ID are
in `decisions.md`.

Phase tags (`P1`...`P8`) show when each table is created. A table may gain
columns in a later phase; that is noted per table.

## 1. Conventions

- **Primary keys:** `id uuid DEFAULT gen_random_uuid()` on every application
  table (ADR-003). Configure before the first migration:

  ```ruby
  # config/initializers/generators.rb
  Rails.application.config.generators do |g|
    g.orm :active_record, primary_key_type: :uuid
  end
  ```

  `ApplicationRecord` sets `self.implicit_order_column = :created_at`.
- **Timestamps:** every table has `created_at` and `updated_at`
  (`null: false`) unless noted as append-only. These are omitted from the
  tables below.
- **Foreign keys:** every `*_id` column has a real foreign key constraint and an
  index. `ON DELETE` is `RESTRICT` (Rails default) unless noted. No cascading
  deletes on business records.
- **Money:** `bigint` columns named `*_cents`, never `float` or `decimal`
  (ADR-004). Every table with amounts has `currency char(3) NOT NULL CHECK
  (currency IN ('NZD','USD'))`.
- **Enums:** stored as `string` with a check constraint listing allowed values,
  mapped with Rails `enum ... validate: true` (ADR-008).
- **Countries:** ISO 3166-1 alpha-2 codes, `char(2)`, upper case.
- **Code columns (`char(2)`, `char(3)`):** in the tables below these mean a
  `string` (`varchar`) column whose check constraint fixes the format, for
  example `country ~ '^[A-Z]{2}$'` or `currency IN ('NZD','USD')`. They are
  not PostgreSQL `char(n)`, because `db/schema.rb` cannot record that type and
  databases built from it would differ from migrated ones (decided
  2026-10-26, feature 6).
- **Email addresses:** `string`, normalised to lower case in the model
  (`normalizes`), with a unique index on `lower(email_address)` where unique.
- **Soft archive:** operational records use `archived_at timestamptz` instead
  of deletion. Issued financial records are never deleted or archived away;
  they are voided (PRD §18.8).
- **Text content:** plain text columns, or Action Text rich text
  (`has_rich_text`, stored in `action_text_rich_texts` and sanitized on render,
  ADR-026) where a field is marked "rich text". Rich text fields have no column
  on their own table and never hold attachments. No raw HTML columns (PRD §15).
- **Attachments:** Active Storage (`active_storage_blobs`,
  `active_storage_attachments`, `active_storage_variant_records`) with UUID
  keys. `has_one_attached` / `has_many_attached` are listed per model.
- **Notation below:** `!` = `NOT NULL`, `FK -> table`, `U` = unique.

## 2. Identity and access (P1)

### users
| Column | Type | Rules |
|---|---|---|
| email_address | string ! | U on `lower(email_address)` |
| password_digest | string ! | `has_secure_password`; invited users get a random password until they accept |
| name | string ! | |
| time_zone | string ! | default `Pacific/Auckland` (A-11) |
| invitation_sent_at | timestamptz | |
| invitation_accepted_at | timestamptz | |
| last_sign_in_at | timestamptz | |
| deactivated_at | timestamptz | deactivated users cannot sign in; sessions destroyed |

Associations: `has_many :sessions, dependent: :destroy`, `has_one
:staff_membership`, `has_many :organization_memberships`, `has_many
:client_organizations, through: :organization_memberships`, `has_many
:project_memberships`, `has_many
:notifications, foreign_key: :recipient_id`.
Model rule: a user cannot have both a staff membership and an active
organisation membership (ADR-024).
Token purposes: `generates_token_for :password_reset` (generator),
`:invitation` (expires 7 days, invalidated by `invitation_accepted_at`).

### sessions
| Column | Type | Rules |
|---|---|---|
| user_id | uuid ! | FK -> users, `ON DELETE CASCADE` |
| ip_address | string | |
| user_agent | string | |
| last_active_at | timestamptz ! | updated at most once per minute; used for expiry |
| mfa_code_digest | string | HMAC digest of the emailed code (ADR-010); cleared on success |
| mfa_code_sent_at | timestamptz | code valid for 10 minutes; resend rate limit |
| mfa_code_attempts | integer ! | default 0; code invalid after 5 |
| mfa_verified_at | timestamptz | required for `/admin` when the user is an administrator |

Index: `(user_id, last_active_at)`.

### staff_memberships
| Column | Type | Rules |
|---|---|---|
| user_id | uuid ! | FK -> users, U |
| role | string ! | `admin` (exactly one, from `techdrive:create_admin`), `staff`, `developer`, `customer_support`, `bookkeeper`; job roles are labels only |
| job_title | string | |
| can_manage_leads | boolean ! | default false (A-04) |
| can_manage_content | boolean ! | default false |
| can_view_finance | boolean ! | default false |
| can_manage_finance | boolean ! | default false; check: implies `can_view_finance` |
| can_access_support | boolean ! | default false |
| can_manage_projects | boolean ! | default false |
| can_approve_time | boolean ! | default false |
| can_view_reports | boolean ! | default false |
| deactivated_at | timestamptz | |

### client_organizations (P1 minimal, P3 complete)
| Column | Type | Rules |
|---|---|---|
| name | string ! | P1 |
| country | char(2) ! | P1 |
| default_currency | char(3) ! | P1; default from country (A-03) |
| status | string ! | P1; `active`, `inactive`, `archived` |
| billing_email | string | P3 |
| phone | string | P3 |
| address_line1, address_line2, city, region, postal_code | string | P3 |
| tax_identifier | string | P3 (for example NZBN or VAT number) |
| notes | text | P3; internal only |
| archived_at | timestamptz | P3; set exactly when `status` is `archived` |

Index: `lower(name)`, `status`. Check `client_organizations_archived_check`:
`(status = 'archived') = (archived_at IS NOT NULL)`. Only archive and restore
(feature 17a) move a record into or out of `archived`; records are never deleted.

### organization_memberships (P1 minimal, P3 complete)
| Column | Type | Rules |
|---|---|---|
| user_id | uuid ! | FK -> users |
| client_organization_id | uuid ! | FK -> client_organizations |
| role | string ! | `owner`, `collaborator` (A-05) |
| billing_contact | boolean ! | default false |
| approver | boolean ! | default false |
| invited_by_id | uuid | FK -> users; P3 |
| deactivated_at | timestamptz | |

Index: U `(user_id, client_organization_id)`; `(client_organization_id, role)`; `invited_by_id`.

### audit_logs (append-only, P1)
| Column | Type | Rules |
|---|---|---|
| actor_id | uuid | FK -> users; null for system/webhook actions |
| actor_label | string ! | `user`, `system`, `stripe`, `resend`, `recipient` (a proposal recipient acting through the signed review link, 22b) |
| action | string ! | dotted name, for example `invoice.issued`, `session.created`, `staff.permissions_changed` |
| auditable_type | string | polymorphic |
| auditable_id | uuid | polymorphic |
| client_organization_id | uuid | FK; scoping for client timelines |
| project_id | uuid | FK added in P4 |
| visibility | string ! | `internal`, `client`; default `internal` |
| metadata | jsonb ! | default `{}`; changed attributes, amounts, reasons; never secrets |
| ip_address | inet | |
| user_agent | string | |
| request_id | string | |
| created_at | timestamptz ! | no `updated_at` |

Indexes: `(auditable_type, auditable_id, created_at)`, `(client_organization_id,
created_at)`, `(project_id, created_at)`, `(actor_id, created_at)`, `(action)`.
Model is `readonly?` once persisted. A `BEFORE UPDATE OR DELETE` trigger that
raises can be added in P8 if stricter guarantees are wanted.

## 3. CMS and public site (P2)

### site_settings (singleton; P2, billing fields P6)
| Column | Type | Rules |
|---|---|---|
| singleton | boolean ! | default true, U, check `singleton = true` |
| agency_name | string ! | |
| contact_email | string | |
| phone | string | |
| address | text | |
| social_links | jsonb ! | `[{"network":"linkedin","url":"https://..."}]`, validated https URLs |
| default_seo_title | string | |
| default_seo_description | string | |
| time_zone | string ! | default `Pacific/Auckland` |
| legal_name | string | P6 (OD-14) |
| nzbn | string | P6 |
| gst_number | string | P6 |
| default_tax_rate_bps | integer | P6 (A-09), check `0..10000` |
| default_tax_label | string | P6 |
| invoice_payment_terms_days | integer ! | P6, default 14 (changeable) |
| bank_instructions_nzd | text | P6 (OD-16) |
| bank_instructions_usd | text | P6 |
| reminder_offsets_days | integer[] ! | P6, default `{-3,0,7}` (A-10) |

### pages
| Column | Type | Rules |
|---|---|---|
| slug | string ! | U; seeded: `home`, `about`, `process`, `pricing`, `contact`, `privacy`, `terms`, `cookies` (served: `home` and the three legal pages) |
| title | string ! | |
| status | string ! | `draft`, `published` |
| published_at | timestamptz | |
| seo_title, seo_description | string | |
| system | boolean ! | seeded pages cannot be deleted |

### page_sections
| Column | Type | Rules |
|---|---|---|
| page_id | uuid ! | FK -> pages, `ON DELETE CASCADE` |
| kind | string ! | `hero`, `intro`, `highlights`, `services`, `featured_portfolio`, `process_steps`, `reasons`, `testimonials`, `faqs`, `cta`, `text` |
| position | integer ! | |
| status | string ! | `draft`, `published` |
| heading, subheading | string | |
| body | rich text | `has_rich_text :body` (no column) |
| cta_label, cta_url, secondary_cta_label, secondary_cta_url | string | URLs must be relative paths or `https://` |
| media_asset_id | uuid | FK -> media_assets |
| items | jsonb ! | default `[]`; structured list for steps/reasons, validated per kind |

Index: `(page_id, position)`.

Fields by kind (feature 11, `PageSection::KINDS`). Fields a kind does not use
must be blank, and a heading is required except for `text`:

| Kind | Fields |
|---|---|
| `hero` | heading, subheading, CTA, secondary CTA, media asset |
| `intro`, `text` | heading, body |
| `cta` | heading, body, CTA |
| `highlights`, `process_steps`, `reasons` | heading, subheading, items |
| `services`, `featured_portfolio`, `testimonials`, `faqs` | heading, subheading |

`items` is `[{"title": "...", "description": "..."}]`, at most 8, plain text
(title required, up to 80 characters; description up to 300). The system
pages are created by the `create_pages` migration (the cookie policy by
`add_cookie_policy_page`, which also renamed "Terms and Conditions" to "Terms
of Service") and by `Page.ensure_system_pages!` for databases loaded from
`schema.rb`.

### navigation_links
| Column | Type | Rules |
|---|---|---|
| location | string ! | `header` (footer links were removed 2026-12-02) |
| label | string ! | |
| url | string ! | relative path or `https://` |
| position | integer ! | |
| new_tab | boolean ! | default false |
| status | string ! | `draft`, `published` |

### media_assets
| Column | Type | Rules |
|---|---|---|
| title | string ! | |
| alt_text | string | required unless `decorative` |
| decorative | boolean ! | default false |
| uploaded_by_id | uuid | FK -> users |

`has_one_attached :file` on the public storage service. Images only.

### services
| Column | Type | Rules |
|---|---|---|
| name | string ! | at most 80 |
| slug | string ! | U |
| summary | string ! | default `''`; at most 200; required to publish |
| description | rich text | `has_rich_text :description` (no column); required to publish |
| image_alt | string | at most 250; required when there is an image, cleared without one |
| position | integer ! | |
| status | string ! | `draft`, `published` |
| published_at | timestamptz | |
| seo_title, seo_description | string | at most 70 and 160 |

Index on `(status, position)`. `has_one_attached :image` (public service, checked
by `PublicImage`). A published service must have a summary and a description;
drafts may have neither. The migration inserts the seven PRD service names as
**drafts** with no summary or description (content is the agency's to write);
`Service.seed_defaults!` does the same for a schema-loaded database with no services.

### portfolio_projects
| Column | Type | Rules |
|---|---|---|
| title | string ! | |
| slug | string ! | U |
| client_name | string | |
| category | string | |
| summary | string | |
| description, challenge, solution | rich text | `has_rich_text` each (no columns) |
| project_url | string | `https://` only |
| completed_on | date | |
| featured | boolean ! | default false |
| featured_image_alt | string | |
| position | integer ! | |
| status | string ! | `draft`, `published` |
| published_at | timestamptz | |
| seo_title, seo_description | string | |

`has_one_attached :featured_image`. Index: `(status, featured, position)`.

### portfolio_images
| Column | Type | Rules |
|---|---|---|
| portfolio_project_id | uuid ! | FK, `ON DELETE CASCADE` |
| alt_text | string ! | |
| position | integer ! | |

`has_one_attached :image`. Gives gallery images their own alt text.

### portfolio_technologies
| Column | Type | Rules |
|---|---|---|
| portfolio_project_id | uuid ! | FK, `ON DELETE CASCADE` |
| name | string ! | |
| position | integer ! | |

Index: U `(portfolio_project_id, lower(name))`.

### testimonials
| Column | Type | Rules |
|---|---|---|
| quote | text ! | |
| author_name | string ! | |
| author_title | string | |
| company | string | |
| portfolio_project_id | uuid | FK |
| permission_confirmed_at | timestamptz | required before `published` (check constraint) |
| permission_confirmed_by_id | uuid | FK -> users |
| position | integer ! | |
| status | string ! | `draft`, `published` |

Check: `status <> 'published' OR permission_confirmed_at IS NOT NULL`. This
enforces PRD §4.2 and §28.16 (no invented testimonials) at database level.

### faqs
| Column | Type | Rules |
|---|---|---|
| question | string ! | |
| answer | rich text ! | `has_rich_text :answer`, presence validated (no column) |
| position | integer ! | |
| status | string ! | `draft`, `published` |

### leads (P2 created, P3 extended)
| Column | Type | Rules |
|---|---|---|
| contact_name | string ! | P2 |
| email | string ! | P2 |
| phone | string | added by the first feature that writes a phone number; the P2 enquiry form asks none (ADR-029) |
| company_name | string | P2 |
| country | string ! | P2; ISO 3166-1 alpha-2 code, check `country ~ '^[A-Z]{2}$'`; the model accepts only the codes in `Country` |
| service_id | uuid | P2, FK -> services (`ON DELETE SET NULL`) |
| service_label | string | P2; copy of the chosen service's name at submission, or "Not sure yet" when the visitor chose that (then `service_id` is null); kept when the service is renamed or deleted |
| timeline | string | P2; `asap`, `1_3_months`, `3_6_months`, `flexible`; required for website enquiries |
| description | text ! | P2 |
| source | string ! | P2; `website`, `referral`, `email`, `phone`, `social`, `other` |
| stage | string ! | P2 default `new`; values `new`, `contacted`, `qualified`, `proposal_sent`, `negotiation`, `won`, `lost` |
| consent_given_at | timestamptz | P2; required when `source = 'website'` |
| consent_version | string | P2; identifies the consent text shown |
| submitted_ip | inet | P2 |
| submitted_user_agent | string | P2; first 1,000 characters |
| budget_cents | bigint | P3; staff estimate (the enquiry form asks no budget, ADR-029) |
| currency | char(3) | P3; required when `budget_cents` present |
| assigned_to_id | uuid | P3 (19b), FK -> users; the one staff member the lead is assigned to, or null for unassigned. Only `User.assignable` people (active, with an active staff membership) can be set; someone deactivated later stays assigned until changed. Each change is an `assignment` activity |
| position | integer ! | not built: Kanban columns list leads newest first (owner decision 2026-12-10, feature 19a) |
| lost_reason | string | P3 (19a); required exactly while `stage` is `lost`, at most 300 characters, staff only; cleared when the lead leaves Lost |
| archived_at | timestamptz | P3 (19a); archived leads leave the pipeline and the lead list and appear on the Archived tab; restore clears it |
| converted_at | timestamptz | P3 (23); set once by `Crm::LeadConversion`, never cleared. Only a current Won lead is converted, and a converted lead stays Won |
| converted_by_id | uuid | P3 (23), FK -> users; the staff member who converted it |
| client_organization_id | uuid | P3 (23), FK; the organisation it was converted into. Several leads may convert into one organisation |
| project_id | uuid | P4 (24), FK; not built yet |

Indexes: `lower(email)` and `created_at` (P2); `(assigned_to_id, stage)`
(P3, 19b; it also serves the foreign key, so `assigned_to_id` has no index of
its own; `(stage, position)` is not built with `position`); `converted_by_id` and
`client_organization_id`, not unique (P3, 23). Checks (P2): the country format; the
`timeline`, `source` and `stage` values; and `source <> 'website' OR
(consent_given_at IS NOT NULL AND consent_version IS NOT NULL)`. Checks (P3):
`leads_converted_check`, `converted_at IS NULL OR (stage = 'won' AND
client_organization_id IS NOT NULL AND converted_by_id IS NOT NULL)` (23);
`budget_cents IS NULL OR currency IS NOT NULL`; `(stage = 'lost') = (lost_reason
IS NOT NULL)` (19a).

### email_deliveries (P2)
| Column | Type | Rules |
|---|---|---|
| mailer | string ! | for example `EnquiryMailer` |
| action | string ! | template type, for example `acknowledgement` |
| recipient | string ! | |
| subject | string | |
| record_type | string | polymorphic: the business record |
| record_id | uuid | |
| status | string ! | `queued`, `sent`, `delivered`, `bounced`, `complained`, `failed` |
| provider_message_id | string | U where not null (Resend email ID) |
| attempts | integer ! | default 0 |
| sent_at, delivered_at, failed_at | timestamptz | |
| error_class | string | |
| error_message | string | truncated to 1,000 chars, no secrets |

Indexes: `(record_type, record_id)`, `(status, created_at)`.

## 4. CRM and proposals (P3)

### lead_activities
| Column | Type | Rules |
|---|---|---|
| lead_id | uuid ! | FK |
| actor_id | uuid | FK -> users; null for system |
| kind | string ! | `note`, `call`, `email`, `meeting`, `stage_change`, `assignment`, `proposal`, `conversion`, `system` |
| body | text | |
| metadata | jsonb ! | default `{}`; for example `{from: "new", to: "contacted"}`; an `assignment` (19b) holds `from_id`, `from_name`, `to_id` and `to_name`, null on an empty side, with the names copied so the timeline needs no user lookups |
| occurred_at | timestamptz ! | |

Index: `(lead_id, occurred_at)`.

### follow_ups
| Column | Type | Rules |
|---|---|---|
| lead_id | uuid ! | FK |
| assigned_to_id | uuid ! | FK -> users |
| due_at | timestamptz ! | |
| note | string | |
| completed_at | timestamptz | |
| completed_by_id | uuid | FK -> users |
| reminder_sent_at | timestamptz | idempotency for the reminder job |

Index: `(assigned_to_id, completed_at, due_at)`; also `lead_id` and
`completed_by_id`. Check `follow_ups_completion_check`: `completed_at` and
`completed_by_id` are set together. Feature 20 built it: a follow-up is
pending until it is done, is never reopened or deleted, and its note is at
most 300 characters.

### document_sequences
| Column | Type | Rules |
|---|---|---|
| document_type | string ! | `proposal`, `invoice`, `receipt`, `credit_note` |
| year | integer ! | |
| last_value | integer ! | default 0 |

Index: U `(document_type, year)`. Check `document_sequences_document_type_check`
lists the four types. Only `Documents::NumberAllocator` (feature 21a) writes
these rows, inside the issuing transaction: it locks the type and year's row
with `SELECT ... FOR UPDATE` (ADR-014), and on the year's first number it
creates the row with `INSERT ... ON CONFLICT DO NOTHING` and then locks it.

### proposals
Feature 21b creates the draft columns (everything below except `revision_of_id`,
`number`, `issued_at`, the decision timestamps, `snapshot` and
`snapshot_digest`), with `proposals_status_check` allowing only `draft`.
Feature 22a (`add_issue_columns_to_proposals`) adds `number` with its unique
index where not null, `issued_at`, `snapshot` and `snapshot_digest`, widens
`proposals_status_check` to the six statuses below and adds
`proposals_issued_check`. Feature 22b (`add_first_viewed_at_to_proposals`)
adds `first_viewed_at`, set by the recipient's first use of the review link,
and `proposals_viewed_check`; the model's status enum gains `viewed`. Feature
22c (`create_proposal_acceptances`) adds `accepted_at` and `rejected_at`, each
set to the recipient's decision time, with `proposals_accepted_check` and
`proposals_rejected_check`; the enum gains `accepted` and `rejected`. Feature
22d (`add_expiry_and_revision_to_proposals`) adds `expired_at`, set when
`ProposalExpiryJob` expires the proposal or when its revision is issued, with
`proposals_expired_check`, and `revision_of_id`, the issued proposal a draft
was copied from (`Crm::ProposalRevision`), with a unique index (one revision
per proposal) and `proposals_revision_of_check`; the enum gains `expired`.

| Column | Type | Rules |
|---|---|---|
| lead_id | uuid | FK |
| client_organization_id | uuid | FK |
| revision_of_id | uuid | FK -> proposals; U; set only when the revision is created (22d) |
| number | string | U where not null; assigned at issue |
| title | string ! | |
| recipient_name | string ! | |
| recipient_email | string ! | |
| scope, deliverables, timeline | text | |
| billing_model | string ! | `fixed_price`, `milestone`, `hourly` |
| currency | char(3) ! | |
| subtotal_cents, tax_cents, total_cents | bigint ! | default 0, check `>= 0` |
| tax_rate_bps | integer | check `0..10000` |
| tax_label | string | |
| payment_terms | text | |
| terms_and_conditions | text | |
| expires_on | date | required before issue |
| status | string ! | `draft`, `sent`, `viewed`, `accepted`, `rejected`, `expired` |
| issued_at, first_viewed_at, accepted_at, rejected_at, expired_at | timestamptz | |
| snapshot | jsonb | set at issue (ADR-013) |
| snapshot_digest | string | SHA-256 hex of the snapshot as JSON with keys sorted (`ProposalSnapshot.digest`), so the stored jsonb copy gives the same digest |
| created_by_id | uuid ! | FK -> users |

Checks: `lead_id IS NOT NULL OR client_organization_id IS NOT NULL` (A-08);
`proposals_issued_check`: `status = 'draft' OR (number IS NOT NULL AND
issued_at IS NOT NULL AND snapshot IS NOT NULL AND snapshot_digest IS NOT
NULL)` (22a); `proposals_viewed_check`: `status <> 'viewed' OR first_viewed_at
IS NOT NULL` (22b); `proposals_accepted_check`: `status <> 'accepted' OR
accepted_at IS NOT NULL`, and `proposals_rejected_check` the same for
`rejected_at` (22c); `proposals_expired_check`: `status <> 'expired' OR
expired_at IS NOT NULL`, and `proposals_revision_of_check`: `revision_of_id IS
NULL OR revision_of_id <> id` (22d). Once issued, the model refuses any change
but `status`, `first_viewed_at`, `accepted_at`, `rejected_at`, `expired_at` and
`updated_at`, and the
proposal's lines and milestones are read-only. Token purpose (22b): `generates_token_for :review` (expires 30
days, embeds whether the proposal is `sent` or `viewed`, so a later status
invalidates every link; `Proposal.find_for_review` also refuses it after
`expires_on`).
`has_one_attached :pdf` (private; stored by `GenerateDocumentPdfJob` from the
issued snapshot, 22a).

### proposal_items
| Column | Type | Rules |
|---|---|---|
| proposal_id | uuid ! | FK, `ON DELETE CASCADE` (only deletable while draft) |
| position | integer ! | |
| description | string ! | |
| quantity | decimal(10,2) ! | check `> 0`; hours for hourly proposals |
| unit_amount_cents | bigint ! | check `>= 0` |
| amount_cents | bigint ! | `round_half_up(quantity * unit_amount_cents)` |

### proposal_milestones
| Column | Type | Rules |
|---|---|---|
| proposal_id | uuid ! | FK, `ON DELETE CASCADE` |
| position | integer ! | |
| title | string ! | |
| description | text | |
| due_on | date | |
| percentage_bps | integer | check `1..10000`; for example deposit 3000 or 5000; NULL for a fixed-amount milestone |
| amount_cents | bigint ! | check `>= 0`; last milestone takes the rounding remainder; the model checks the sum equals the proposal total |

Built in feature 21c (ADR-031). Index `(proposal_id, position)`, not unique.
A schedule splits the proposal's `total_cents` (tax included) one way: by
percentage, adding up to exactly 100%, or by fixed amounts, adding up to
exactly the total. The model checks both on every save and refuses milestones
on an Hourly proposal; these rules depend on the parent's total, so they are
not database constraints.

### proposal_acceptances
Built in feature 22c: the recipient's one decision on an issued proposal
(OD-06), written by `Crm::ProposalAcceptance` under the proposal's row lock. A
click-to-accept record, not an electronic signature. The model treats a saved
row as read-only, so it has `created_at` and no `updated_at`. `user_id` is
not built yet: the portal feature that lets a signed-in client decide adds it.

| Column | Type | Rules |
|---|---|---|
| proposal_id | uuid ! | FK, U: one decision per proposal |
| decision | string ! | `accepted`, `rejected` |
| signer_name | string ! | as typed, trimmed; at most 100 characters |
| signer_email | string ! | as typed, trimmed and lowercased; at most 255 characters |
| user_id | uuid | FK -> users when decided from the portal (not built yet) |
| reason | text | rejections only, optional; at most 10,000 characters |
| snapshot_digest | string ! | the digest of the terms the recipient was shown; equals `proposals.snapshot_digest` when written |
| ip_address | inet | the request's |
| user_agent | string | the request's |
| decided_at | timestamptz ! | |
| created_at | timestamptz ! | |

Checks: `proposal_acceptances_decision_check` keeps `decision` to the two
values; `proposal_acceptances_reason_check`: `decision = 'rejected' OR reason
IS NULL`. The proposal foreign key has no cascade.

### notifications (P3, 19b)
In-app notifications for staff, created by `Notifications::Notifier` from
`NotificationJob`, with recipients worked out when the job runs. 19b creates
`enquiry.received` (every lead manager, for each new website enquiry; no
backfill) and `lead.assigned` (the new assignee, unless they assigned
themselves); the other events are reserved for later features.

| Column | Type | Rules |
|---|---|---|
| recipient_id | uuid ! | FK -> users, `ON DELETE CASCADE` |
| actor_id | uuid | FK -> users; null for `enquiry.received` |
| event | string ! | `lead.assigned`, `enquiry.received`, `project.assigned`, `message.created`, `milestone.submitted`, `milestone.approved`, `change_request.submitted`, `invoice.issued`, `payment.received`, `invoice.overdue` |
| notifiable_type | string ! | polymorphic |
| notifiable_id | uuid ! | |
| params | jsonb ! | default `{}`; display data only, rendered as escaped text: `{contact_name, service_label}` for `enquiry.received`, `{contact_name, actor_name}` for `lead.assigned` |
| read_at | timestamptz | null while unread |

Indexes: `(recipient_id, read_at, created_at)`, which also serves the
recipient foreign key; `(notifiable_type, notifiable_id)`; `actor_id`. Check:
`notifications_event_check` keeps `event` to the values above.

## 5. Project management (P4)

### projects
| Column | Type | Rules |
|---|---|---|
| client_organization_id | uuid ! | FK |
| proposal_id | uuid | FK; the accepted proposal it came from |
| name | string ! | |
| description | text | |
| project_type | string ! | `website`, `web_app`, `saas`, `ecommerce`, `portal`, `integration`, `maintenance`, `other` |
| billing_model | string ! | `fixed_price`, `milestone`, `hourly` |
| currency | char(3) ! | locked once any invoice exists |
| agreed_budget_cents | bigint | check `>= 0` |
| default_hourly_rate_cents | bigint | A-06 |
| start_on, due_on | date | check `due_on >= start_on` |
| status | string ! | `draft`, `planning`, `active`, `on_hold`, `awaiting_client`, `completed`, `cancelled`, `archived` |
| project_manager_id | uuid | FK -> users (must be staff) |
| progress_percent | integer ! | default 0, check `0..100`; manual, with a suggested value from milestones |
| completed_at, archived_at | timestamptz | |

Indexes: `(client_organization_id, status)`, `(project_manager_id)`, U `(id,
currency)` for composite foreign keys.

### project_memberships
| Column | Type | Rules |
|---|---|---|
| project_id | uuid ! | FK, `ON DELETE CASCADE` |
| user_id | uuid ! | FK |
| role | string ! | `staff`, `client_collaborator` |
| hourly_rate_cents | bigint | staff only, in project currency (A-06) |

Index: U `(project_id, user_id)`; `(user_id)`.

### project_phases
| Column | Type | Rules |
|---|---|---|
| project_id | uuid ! | FK |
| name | string ! | |
| position | integer ! | |
| start_on, due_on | date | |
| status | string ! | `pending`, `active`, `completed` |

### milestones
| Column | Type | Rules |
|---|---|---|
| project_id | uuid ! | FK |
| project_phase_id | uuid | FK |
| title | string ! | |
| description | text | |
| deliverables | text | |
| due_on | date | |
| position | integer ! | |
| status | string ! | `pending`, `in_progress`, `submitted`, `changes_requested`, `approved`, `completed` |
| requires_client_approval | boolean ! | default true |
| submission_round | integer ! | default 0; incremented on each submit |
| billable | boolean ! | default false |
| billing_amount_cents | bigint | required when `billable` |
| percentage_bps | integer | optional, from the proposal schedule |
| currency | char(3) ! | composite FK `(project_id, currency)` -> `projects(id, currency)` |
| invoice_item_id | uuid | FK -> invoice_items, U where not null; P6 column; cleared when the invoice is voided |
| submitted_at, approved_at, completed_at | timestamptz | |

Index: `(project_id, position)`, `(status, due_on)`.

### tasks
| Column | Type | Rules |
|---|---|---|
| project_id | uuid ! | FK |
| milestone_id | uuid | FK |
| assignee_id | uuid | FK -> users (staff) |
| created_by_id | uuid ! | FK -> users |
| title | string ! | |
| description | text | |
| priority | string ! | `low`, `medium`, `high`, `urgent` |
| status | string ! | `todo`, `in_progress`, `in_review`, `blocked`, `completed` |
| due_on | date | |
| estimated_minutes | integer | check `> 0` |
| actual_minutes | integer ! | default 0; recalculated from time entries |
| position | integer ! | |
| completed_at | timestamptz | |

Indexes: `(project_id, status, position)`, `(assignee_id, status, due_on)`.
`has_many_attached :attachments` (private). Tasks are internal-only in v1;
clients see milestones (see `authorization.md`).

### task_comments
| Column | Type | Rules |
|---|---|---|
| task_id | uuid ! | FK, `ON DELETE CASCADE` |
| author_id | uuid ! | FK -> users |
| body | text ! | |

`has_many_attached :attachments` (private).

### time_entries
| Column | Type | Rules |
|---|---|---|
| user_id | uuid ! | FK -> users |
| project_id | uuid ! | FK |
| task_id | uuid | FK |
| description | string | |
| work_date | date ! | |
| started_at | timestamptz | timer start |
| ended_at | timestamptz | null while running |
| duration_minutes | integer | check `> 0` when not running |
| billable | boolean ! | default true |
| status | string ! | `running`, `draft`, `submitted`, `approved`, `rejected` |
| approved_by_id | uuid | FK -> users |
| approved_at | timestamptz | |
| rate_cents | bigint | snapshot at approval; required when `approved AND billable` |
| currency | char(3) ! | composite FK `(project_id, currency)` -> `projects(id, currency)` |
| invoice_item_id | uuid | FK -> invoice_items; P6 column; cleared when the invoice is voided |

Indexes: partial U `(user_id) WHERE status = 'running'` (one running timer per
user); `(project_id, status, billable)`; `(invoice_item_id)`.
Check: `status <> 'approved' OR NOT billable OR rate_cents IS NOT NULL`.

### project_files
| Column | Type | Rules |
|---|---|---|
| project_id | uuid ! | FK |
| uploaded_by_id | uuid ! | FK -> users |
| milestone_id | uuid | FK; for deliverables |
| category | string ! | `deliverable`, `brief`, `design`, `contract`, `asset`, `other` |
| visibility | string ! | `internal`, `client`; default `internal` (private by default) |
| title | string ! | |
| description | string | |
| version_group_id | uuid ! | same value for all versions of one document |
| version_number | integer ! | |
| archived_at | timestamptz | |

`has_one_attached :file` (private service). Index: U `(version_group_id,
version_number)`, `(project_id, visibility, category)`.

## 6. Collaboration (P5)

### conversations
| Column | Type | Rules |
|---|---|---|
| project_id | uuid ! | FK |
| kind | string ! | `client`, `internal` |
| title | string ! | |
| created_by_id | uuid ! | FK -> users |
| last_message_at | timestamptz | |
| archived_at | timestamptz | |

Index: `(project_id, kind, last_message_at)`.

### messages
| Column | Type | Rules |
|---|---|---|
| conversation_id | uuid ! | FK |
| author_id | uuid ! | FK -> users |
| body | text ! | plain text rendered with `simple_format` and auto-linking |

`has_many_attached :attachments` (private). Index: `(conversation_id,
created_at)`. Messages are not editable or deletable in v1 (audit trail).

### conversation_reads
| Column | Type | Rules |
|---|---|---|
| conversation_id | uuid ! | FK, `ON DELETE CASCADE` |
| user_id | uuid ! | FK, `ON DELETE CASCADE` |
| last_read_at | timestamptz ! | |

Index: U `(conversation_id, user_id)`.

### change_requests
| Column | Type | Rules |
|---|---|---|
| project_id | uuid ! | FK |
| requested_by_id | uuid ! | FK -> users |
| title | string ! | |
| description | text ! | |
| priority | string ! | `low`, `medium`, `high`, `urgent` |
| status | string ! | `submitted`, `under_review`, `quoted`, `awaiting_approval`, `approved`, `rejected`, `in_progress`, `completed` |
| scope_impact | text | |
| cost_impact_cents | bigint | may be 0; check `>= 0` |
| currency | char(3) ! | composite FK to `projects(id, currency)` |
| timeline_impact_days | integer | |
| implementation_notes | text | internal only |
| quote_version | integer ! | default 0; incremented when re-quoted |
| quoted_at, decided_at, completed_at | timestamptz | |

`has_many_attached :attachments` (private). Index: `(project_id, status)`.

### change_request_approvals
| Column | Type | Rules |
|---|---|---|
| change_request_id | uuid ! | FK |
| user_id | uuid ! | FK -> users |
| decision | string ! | `approved`, `rejected` |
| quote_version | integer ! | |
| cost_impact_cents | bigint | copy at decision time |
| timeline_impact_days | integer | copy at decision time |
| comment | text | |
| ip_address | inet | |

Index: U `(change_request_id, quote_version)`.

### milestone_approvals
| Column | Type | Rules |
|---|---|---|
| milestone_id | uuid ! | FK |
| user_id | uuid ! | FK -> users |
| decision | string ! | `approved`, `changes_requested` |
| submission_round | integer ! | |
| comment | text | required for `changes_requested` |
| ip_address | inet | |

Index: U `(milestone_id, submission_round)`.

### notification_preferences
| Column | Type | Rules |
|---|---|---|
| user_id | uuid ! | FK, `ON DELETE CASCADE` |
| event | string ! | same values as `notifications.event` |
| email_enabled | boolean ! | default true |

Index: U `(user_id, event)`. Missing row means enabled. Financial and security
emails (invoice issued, receipts, password reset, invitations) are always sent.

## 7. Billing (P6)

### invoices
| Column | Type | Rules |
|---|---|---|
| client_organization_id | uuid ! | FK |
| project_id | uuid | FK |
| number | string | U where not null; assigned at issue |
| kind | string ! | `fixed_price`, `milestone`, `hourly`, `other` |
| status | string ! | `draft`, `issued`, `partially_paid`, `paid`, `overdue`, `voided` |
| currency | char(3) ! | immutable once issued |
| issue_date | date | set at issue |
| due_date | date | required at issue; check `due_date >= issue_date` |
| subtotal_cents, tax_cents, total_cents | bigint ! | default 0; check `>= 0`; `total = subtotal + tax` |
| amount_paid_cents | bigint ! | default 0; sum of allocations net of refunds |
| credited_cents | bigint ! | default 0; sum of issued credit notes |
| outstanding_cents | bigint | stored generated column: `total_cents - amount_paid_cents - credited_cents` |
| payment_instructions | text | copied from settings by currency at issue |
| notes | text | shown on the invoice |
| snapshot | jsonb | ADR-013 |
| issued_at, paid_at, voided_at | timestamptz | |
| issued_by_id, voided_by_id | uuid | FK -> users |
| void_reason | string | required when voided |
| last_reminder_offset | integer | last reminder sent (idempotency, A-10) |
| stripe_checkout_session_id | string | current open session (ADR-015) |
| stripe_checkout_expires_at | timestamptz | |

Indexes: U `(id, currency)`; `(client_organization_id, status)`; `(status,
due_date)`; `(project_id)`.
Checks: `amount_paid_cents >= 0`, `credited_cents >= 0`,
`amount_paid_cents + credited_cents <= total_cents`,
`status = 'draft' OR (number IS NOT NULL AND snapshot IS NOT NULL AND issue_date IS NOT NULL)`,
`status <> 'voided' OR void_reason IS NOT NULL`.
`has_one_attached :pdf`, `has_many_attached :payment_proofs` (client uploads;
never change payment state).

### invoice_items
| Column | Type | Rules |
|---|---|---|
| invoice_id | uuid ! | FK, `ON DELETE CASCADE` (only possible while draft) |
| position | integer ! | |
| kind | string ! | `fixed`, `milestone`, `time`, `adjustment` |
| description | string ! | |
| quantity | decimal(10,2) ! | check `> 0` |
| unit_amount_cents | bigint ! | |
| amount_cents | bigint ! | check `>= 0` |
| tax_rate_bps | integer ! | default 0, check `0..10000` |
| tax_label | string | |
| tax_cents | bigint ! | `round_half_up(amount_cents * tax_rate_bps / 10000)` |
| source_milestone_id | uuid | FK -> milestones; history reference (not unique) |

Billing claims live on the source records: `milestones.invoice_item_id` and
`time_entries.invoice_item_id` (both unique). Voiding clears the claims in the
same transaction while invoice items, snapshots and `source_milestone_id` keep
the history.

### payments
| Column | Type | Rules |
|---|---|---|
| client_organization_id | uuid ! | FK |
| method | string ! | `stripe`, `bank_transfer` |
| status | string ! | `pending`, `succeeded`, `failed`, `refunded`, `partially_refunded` |
| currency | char(3) ! | |
| amount_cents | bigint ! | check `> 0` |
| allocated_cents | bigint ! | default 0; check `allocated_cents <= amount_cents` |
| refunded_cents | bigint ! | default 0; check `refunded_cents <= amount_cents` |
| received_on | date ! | |
| provider_reference | string ! | Stripe PaymentIntent ID, or bank reference |
| stripe_checkout_session_id | string | |
| stripe_charge_id | string | |
| recorded_by_id | uuid | FK -> users; null for Stripe |
| notes | text | |

Indexes: U `(method, provider_reference)`; U `(id, currency)`;
`(client_organization_id, received_on)`.
Unallocated amounts (`amount_cents - allocated_cents - refunded_cents > 0`)
appear on an admin "needs attention" list (ADR-015).

### payment_allocations
| Column | Type | Rules |
|---|---|---|
| payment_id | uuid ! | composite FK `(payment_id, currency)` -> `payments(id, currency)` |
| invoice_id | uuid ! | composite FK `(invoice_id, currency)` -> `invoices(id, currency)` |
| currency | char(3) ! | |
| amount_cents | bigint ! | check `> 0` |
| created_by_id | uuid | FK -> users |

Index: U `(payment_id, invoice_id)`; `(invoice_id)`. The composite foreign keys
make a cross-currency allocation impossible at database level.

### receipts
| Column | Type | Rules |
|---|---|---|
| payment_id | uuid ! | FK, U (one receipt per confirmed payment) |
| number | string ! | U |
| issued_at | timestamptz ! | |
| snapshot | jsonb ! | agency, client, amount, currency, method, reference, allocated invoices |
| emailed_at | timestamptz | |

`has_one_attached :pdf`. Created only when `payments.status = 'succeeded'`.

### credit_notes
| Column | Type | Rules |
|---|---|---|
| invoice_id | uuid ! | composite FK `(invoice_id, currency)` -> `invoices(id, currency)` |
| client_organization_id | uuid ! | FK |
| number | string | U where not null |
| status | string ! | `draft`, `issued` |
| currency | char(3) ! | |
| amount_cents, tax_cents, total_cents | bigint ! | check `total_cents > 0` |
| reason | string ! | |
| snapshot | jsonb | set at issue |
| issued_at | timestamptz | |
| issued_by_id | uuid | FK -> users |

`has_one_attached :pdf`. The issuing service checks the credit does not exceed
the invoice's remaining balance; the invoices check constraint backs this up.

### refunds
| Column | Type | Rules |
|---|---|---|
| payment_id | uuid ! | composite FK `(payment_id, currency)` -> `payments(id, currency)` |
| currency | char(3) ! | |
| amount_cents | bigint ! | check `> 0` |
| status | string ! | `pending`, `succeeded`, `failed` |
| stripe_refund_id | string | U where not null |
| reason | string | |
| recorded_by_id | uuid | FK -> users |
| refunded_at | timestamptz | |

### stripe_webhook_events
| Column | Type | Rules |
|---|---|---|
| stripe_event_id | string ! | U |
| event_type | string ! | |
| livemode | boolean ! | production rejects test-mode events and vice versa |
| payload | jsonb ! | verified event body |
| status | string ! | `pending`, `processed`, `ignored`, `failed` |
| attempts | integer ! | default 0 |
| last_error | string | |
| received_at | timestamptz ! | |
| processed_at | timestamptz | |

Index: `(status, received_at)`.

## 8. ERD

Shown per domain for readability. Primary keys are UUIDs throughout.

### 8.1 Identity, organisations and projects

```mermaid
erDiagram
  users ||--o{ sessions : has
  users ||--o| staff_memberships : "is staff via"
  users ||--o{ organization_memberships : "is client via"
  client_organizations ||--o{ organization_memberships : has
  client_organizations ||--o{ projects : owns
  users ||--o{ project_memberships : has
  projects ||--o{ project_memberships : has
  projects ||--o{ project_phases : has
  project_phases ||--o{ milestones : groups
  projects ||--o{ milestones : has
  milestones ||--o{ tasks : groups
  projects ||--o{ tasks : has
  tasks ||--o{ task_comments : has
  projects ||--o{ time_entries : has
  tasks ||--o{ time_entries : "logged on"
  users ||--o{ time_entries : logs
  projects ||--o{ project_files : has
  users ||--o{ projects : "manages (project_manager_id)"
```

### 8.2 CRM

```mermaid
erDiagram
  leads ||--o{ lead_activities : has
  leads ||--o{ follow_ups : has
  users ||--o{ leads : "assigned"
  services ||--o{ leads : "requested"
  leads ||--o{ proposals : "pre-conversion"
  client_organizations ||--o{ proposals : receives
  proposals ||--o{ proposal_items : has
  proposals ||--o{ proposal_milestones : has
  proposals ||--o| proposal_acceptances : "decided by"
  proposals ||--o| proposals : "revision_of"
  leads }o--o| client_organizations : "converts to"
  leads }o--o| projects : "converts to"
  proposals ||--o{ projects : "accepted into"
```

### 8.3 Collaboration

```mermaid
erDiagram
  projects ||--o{ conversations : has
  conversations ||--o{ messages : has
  conversations ||--o{ conversation_reads : tracks
  users ||--o{ messages : writes
  projects ||--o{ change_requests : has
  change_requests ||--o{ change_request_approvals : has
  milestones ||--o{ milestone_approvals : has
  users ||--o{ notifications : receives
  users ||--o{ notification_preferences : sets
```

### 8.4 Billing

```mermaid
erDiagram
  client_organizations ||--o{ invoices : billed
  projects ||--o{ invoices : billed
  invoices ||--o{ invoice_items : has
  invoice_items ||--o| milestones : "claims (milestones.invoice_item_id)"
  invoice_items ||--o{ time_entries : "claims (time_entries.invoice_item_id)"
  client_organizations ||--o{ payments : makes
  payments ||--o{ payment_allocations : "allocated by"
  invoices ||--o{ payment_allocations : "paid by"
  payments ||--o| receipts : confirms
  payments ||--o{ refunds : "refunded by"
  invoices ||--o{ credit_notes : "credited by"
  stripe_webhook_events }o--|| payments : "may create"
```

### 8.5 CMS and operations

```mermaid
erDiagram
  pages ||--o{ page_sections : has
  media_assets ||--o{ page_sections : illustrates
  portfolio_projects ||--o{ portfolio_images : has
  portfolio_projects ||--o{ portfolio_technologies : uses
  portfolio_projects ||--o{ testimonials : "about"
  users ||--o{ audit_logs : acts
  client_organizations ||--o{ audit_logs : scopes
  email_deliveries }o--o| leads : "about (polymorphic)"
```

`services`, `faqs`, `navigation_links` and `site_settings` stand alone.

## 9. Database-level invariants

| Invariant | Enforcement |
|---|---|
| Amounts never negative where they should not be | `CHECK (... >= 0)` / `> 0` per table |
| Invoice never over-paid or over-credited | `CHECK (amount_paid_cents + credited_cents <= total_cents)` |
| Payment never over-allocated or over-refunded | `CHECK (allocated_cents <= amount_cents)`, `CHECK (refunded_cents <= amount_cents)` |
| Allocations, refunds, credit notes, milestones, time entries and change requests share their parent's currency | Composite FKs to `(id, currency)` unique indexes |
| Currency is NZD or USD | `CHECK (currency IN ('NZD','USD'))` |
| Issued documents have numbers and snapshots | `CHECK (status = 'draft' OR (number IS NOT NULL AND snapshot IS NOT NULL))` |
| Unique document numbers | Unique partial indexes on `number` |
| One receipt per payment | Unique `receipts.payment_id` |
| No duplicate provider payments | Unique `(method, provider_reference)` |
| No duplicate Stripe events or refunds | Unique `stripe_event_id`, `stripe_refund_id` |
| Time entry and milestone billed at most once at a time | Unique `invoice_item_id` on each |
| One running timer per user | Partial unique index |
| One decision per milestone round, change-request quote, proposal | Unique composite indexes |
| Testimonials published only with permission | `CHECK` on `testimonials` |
| Converted leads link an organisation | `CHECK` on `leads` |
| Enum values valid | `CHECK (column IN (...))` per enum |
| No cascading deletes of business data | FK `ON DELETE RESTRICT` default; cascades only on pure child rows (items of drafts, sections, reads, sessions) |

## 10. Migration plan

Migrations are created by the phase that needs them, never all at once.
Each phase's migrations must run cleanly up and down (`db:migrate`,
`db:rollback STEP=n`, `db:migrate`) before the phase is complete.

| Order | Phase | Migration |
|---|---|---|
| 1 | P1 | Generator config for UUIDs (initializer, not a migration) |
| 2 | P1 | `enable_extension "pgcrypto"` only if the server is older than PG 13 (not needed locally on PG 14) |
| 3 | P1 | `create_users` (from authentication generator, extended) |
| 4 | P1 | `create_sessions` (from generator, extended) |
| 5 | P1 | `create_staff_memberships` |
| 6 | P1 | `create_client_organizations` (minimal) |
| 7 | P1 | `create_organization_memberships` (minimal) |
| 8 | P1 | `create_audit_logs` |
| 9 | P2 | `active_storage:install`, `action_text:install` (UUID keys via generator config) |
| 10 | P2 | `create_site_settings`, `create_pages`, `create_media_assets`, `create_page_sections`, `create_navigation_links` |
| 11 | P2 | `create_services`, `create_portfolio_projects`, `create_portfolio_images`, `create_portfolio_technologies`, `create_testimonials`, `create_faqs` |
| 12 | P2 | `create_leads`, `create_email_deliveries` |
| 13 | P3 | `complete_client_organizations`, `complete_organization_memberships` |
| 14 | P3 | `extend_leads_for_crm`, `create_lead_activities`, `create_follow_ups`; feature 19a added `add_pipeline_fields_to_leads` (`lost_reason`, `archived_at` and the lost-reason check); feature 20 added `create_follow_ups` (with the completion check); feature 23 added `add_conversion_to_leads` (`converted_at`, `converted_by_id`, `client_organization_id`, their indexes and foreign keys, and `leads_converted_check`) |
| 15 | P3 | `create_document_sequences` |
| 16 | P3 | `create_proposals`, `create_proposal_items`, `create_proposal_milestones`, `create_proposal_acceptances`; feature 22a added `add_issue_columns_to_proposals` (`number`, `issued_at`, `snapshot`, `snapshot_digest`, the widened status check and the issued check); feature 22c's `create_proposal_acceptances` also adds `accepted_at`, `rejected_at` and their checks to `proposals`; feature 22d added `add_expiry_and_revision_to_proposals` (`expired_at`, `revision_of_id` with its unique index and foreign key, and their checks) |
| 17 | P3 | `create_notifications`; feature 19b added it with `add_assigned_to_to_leads` (`leads.assigned_to_id` and its `(assigned_to_id, stage)` index) |
| 18 | P4 | `create_projects` (+ unique `(id, currency)`), `create_project_memberships`, `add_project_to_leads`, `add_project_to_audit_logs` |
| 19 | P4 | `create_project_phases`, `create_milestones`, `create_tasks`, `create_task_comments` |
| 20 | P4 | `create_time_entries` (+ partial unique running timer) |
| 21 | P4 | `create_project_files` |
| 22 | P5 | `create_conversations`, `create_messages`, `create_conversation_reads` |
| 23 | P5 | `create_milestone_approvals`, `create_change_requests`, `create_change_request_approvals` |
| 24 | P5 | `create_notification_preferences` |
| 25 | P6 | `add_billing_settings_to_site_settings` |
| 26 | P6 | `create_invoices` (generated column, checks), `create_invoice_items` |
| 27 | P6 | `add_invoice_item_to_milestones`, `add_invoice_item_to_time_entries` |
| 28 | P6 | `create_payments`, `create_payment_allocations`, `create_refunds` |
| 29 | P6 | `create_receipts`, `create_credit_notes` |
| 30 | P6 | `create_stripe_webhook_events` |
| 31 | P7 | Report indexes only if query plans show they are needed |
| 32 | P8 | Optional: append-only trigger on `audit_logs`; index review from production-like data |

Schema format: the check constraints, composite foreign keys and generated
columns are all supported by `db/schema.rb` in Rails 8.1, so `schema.rb` is
kept, and code columns are `string` with check constraints (see Conventions).
Switch to `structure.sql` only if the optional `audit_logs` trigger (last row) is added.
