# Feature: Proposal drafts and line items

**From build-plan:** feature 21b
**Build attempt:** 1
**Status:** verified
**Branch:** feature/proposal-drafts-and-line-items

## Goal

Staff who manage leads can draft a proposal for a lead or a client
organisation, fill in every PRD §7 field except milestones, add priced line
items with a live totals preview, and save it. The server works out every
total and the tax. Drafts are listed at `/admin/proposals`. Each one has a
read-only preview page, and they also appear on the lead's page and on the
organisation's new Proposals tab.

This feature only creates drafts. It does not number, issue, email or render
a proposal as a PDF, and it adds no milestones. Those come in 21c, 21d and 22.

## In scope

- **Schema.** A `proposals` table with the columns a draft uses, and a
  `proposal_items` table, both following `docs/database-schema.md` §4 (see
  Data / contracts).
- **Models.** `Proposal` and `ProposalItem`, with:
  - form values parsed into cents and basis points with exact maths;
  - line amounts, subtotal, tax and total worked out on every save;
  - lines renumbered in display order;
  - refusal while the lead or organisation is archived.
- **`Admin::ProposalPolicy`.** Administrators, and staff with
  `can_manage_leads`, may list, view, create and edit proposals.
- **Proposal list** at `/admin/proposals`: newest first, paginated, with an
  empty state and a "Proposals" sidebar link.
- **Preview page** at `/admin/proposals/:id`. It shows every field, the line
  items and the totals.
- **Draft form.** Start a draft from a lead or from an organisation, then edit
  and update it. Fields:
  - recipient name and email;
  - title, scope, deliverables and timeline;
  - billing model, currency, expiry date and payment terms;
  - line items;
  - tax rate and tax label;
  - terms and conditions.
- **Lead page.** A Proposals section listing the lead's proposals, with a
  "Draft proposal" button.
- **Organisation overview.** A Proposals tab beside Profile and Contacts,
  listing the organisation's proposals, with a "Draft proposal" button.
- **`line-items` Stimulus controller.** It adds and removes lines and shows a
  live totals preview. The server recalculates everything when you save.
- **Docs.** Update `docs/authorization.md` §3.1, the "Proposals: create, edit
  draft, issue" row, to name the policy and paths. Add a one-line note under
  `proposals` in `docs/database-schema.md` saying which columns 21b creates
  and that 22 adds the issue columns and widens the status check.

## Out of scope

- Milestones: `proposal_milestones`, percentage schedules, and milestones in
  the builder and preview (21c).
- PDFs: Prawn, `ProposalPdf`, `GenerateDocumentPdfJob`, and
  `has_one_attached :pdf` (21d).
- Issuing a proposal and everything after it (22):
  - numbering with `Documents::NumberAllocator`, snapshot and digest;
  - the issue email, signed review link, acceptance and expiry job;
  - revisions;
  - the columns `number`, `snapshot`, `snapshot_digest`, `issued_at`,
    `first_viewed_at`, `accepted_at`, `rejected_at`, `expired_at` and
    `revision_of_id`;
  - widening the status check, and making non-drafts read-only.
- Side effects of drafting: no lead stage change (it stays put until a
  proposal is issued in 22), no lead activity entry, no notification, and no
  audit event. The audit catalogue in `docs/authorization.md` §7 starts at
  `proposal.issued`.
- Deleting, archiving or duplicating drafts, and drag-to-reorder for lines.
- Portal proposal screens (22 onwards), lead conversion (23), and a default
  tax rate and label from agency settings (35).
- Search or filters on the proposal list. In 21b every proposal is a draft.

## Build loop

The config sets `workflow.stepReview: "feature"` and
`workflow.checkpointCommits: "disabled"`. `/implement` builds the steps in
order and runs each step's checks. It then presents one review packet for the
whole feature. There are no checkpoint commits; `/complete` creates the single
feature commit after review.

The regular quality gates come from config:

- audit: manual;
- independent review: when-sensitive;
- check: manual;
- try guide: when-testable.

This feature stores money amounts and adds a policy. Those are the parts the
when-sensitive review would look at.

If a step exposes a gap in the contract, stop and ask instead of guessing.

## Build steps

- [x] 1. **Proposal tables and models.**
  - Add the migration `db/migrate/<timestamp>_create_proposals.rb`, creating
    `proposals` and `proposal_items` exactly as in Data / contracts, and
    commit `db/schema.rb` with it.
  - Add `app/models/proposal.rb` and `app/models/proposal_item.rb`.
  - Add `has_many :proposals` to `Lead` and `ClientOrganization`, with no
    `dependent:` option, matching how those records are kept. Update their
    header comments.
  - Add `Proposal.draft_for(lead_or_organization, created_by:)`, which
    builds an unsaved draft with the defaults in Data / contracts, and
    `Proposal#update_draft(attributes)`, which assigns and saves under a row
    lock.
  - Add the virtual form values `ProposalItem#unit_amount` and
    `Proposal#tax_rate_percent`, and the line, subtotal, tax and total
    calculation.
  - Add attribute names to `config/locales/en.yml`, such as "Tax rate (%)"
    and "Unit amount".
  - Add factories `spec/factories/proposals.rb` (lead-owned by default,
    with a `:for_organization` trait) and `spec/factories/proposal_items.rb`.
  - **Done when:**
    - `bin/rails db:migrate` writes both tables, their foreign keys and every
      check constraint into `db/schema.rb`;
    - `bundle exec rspec spec/models/proposal_spec.rb spec/models/proposal_item_spec.rb`
      passes, covering the worked examples, parsing, the ceiling,
      normalisation, the archived-parent refusal, the `draft_for` defaults,
      renumbering, and each database check (rows written with
      `update_columns` or `insert_all`, which skip validations, raise
      `ActiveRecord::StatementInvalid`).

- [x] 2. **Policy, proposal list and preview page.**
  - Add `app/policies/admin/proposal_policy.rb` as in Data / contracts.
  - Add `resources :proposals, only: %i[ index show ]` under
    `namespace :admin`.
  - Add `Admin::ProposalsController#index` and `#show`. Authorize the class
    first, then load through `policy_scope([ :admin, Proposal ])`, as
    `Admin::LeadsController` does. The index includes `Pagy::Method` with
    `PER_PAGE = 25` and the same `requested_page` and `Pagy::RangeError`
    redirect as the lead list.
  - Order the list by `updated_at desc, id desc`, preloading `:lead` and
    `:client_organization`.
  - Build `admin/proposals/index.html.erb` with `components/table`. Columns:
    - Title: links to the preview; this is the primary column.
    - For: the lead's contact name, plus the company in brackets when there
      is one, or the organisation's name, linked to that record.
    - Total: `components/amount`.
    - Status: `status_badge`.
    - Updated: `<time>`.

    Add `components/pagination`, and use `components/empty_state` when there
    are no proposals: "No proposals yet", with the message "Draft a proposal
    from a lead's page or a client's Proposals tab."
  - Build `admin/proposals/show.html.erb`, the preview page:
    - Breadcrumbs: Proposals, then the title.
    - Header: the title and the status badge.
    - Cards:
      - Recipient;
      - Project: scope, deliverables and timeline;
      - Commercial terms: billing model, currency, expiry date and payment
        terms;
      - Line items: a `components/table` with Description, Quantity, Unit
        amount and Amount, and an empty state when there are none;
      - Totals: Subtotal, the tax row and Total;
      - Terms and conditions.
    - Text is escaped and keeps line breaks with
      `whitespace-pre-line break-words`, never HTML.
    - Fields with no value show "Not given".
    - Load items once, in position order.
  - Add `app/helpers/proposals_helper.rb` with `proposal_party(proposal)`
    for the For text and link target, and `proposal_tax_label(proposal)`,
    which gives "GST (15%)", or "No tax" without a rate.
  - In the `app/views/layouts/admin.html.erb` sidebar, add a "Proposals" item
    after "Follow-ups", only when `policy([ :admin, Proposal ]).index?`, and
    add `"admin/proposals" => "Proposals"` to `sections`. Use an existing icon
    from the `icon` helper's set.
  - Update the `docs/authorization.md` §3.1 proposals row.
  - **Done when:**
    - `bundle exec rspec spec/policies/admin/proposal_policy_spec.rb spec/requests/admin/proposals_spec.rb spec/requests/security/route_walk_spec.rb`
      passes;
    - the request spec covers:
      - the access matrix: administrator and `world.staff_leads` get 200;
        base staff get 403 on index and show, refused before any lookup;
      - an unknown id gives 404;
      - a proposal titled `<script>alert(1)</script>` renders as text;
      - pagination, and a stale page redirecting to the last page;
      - query counts that stay the same when proposals are added to the
        list, and when items are added to the preview, using the
        `sql.active_record` counter pattern from
        `spec/requests/admin/leads_spec.rb`.

- [x] 3. **Draft from a lead, edit and update.**
  - Routes:
    - `resources :proposals, only: %i[ new create ]` inside the existing
      `scope module: :leads` block;
    - extend `resources :proposals` under `namespace :admin` to
      `only: %i[ index show edit update ]`.
  - Add `app/controllers/admin/leads/proposals_controller.rb` with `#new` and
    `#create`:
    - authorize `[ :admin, Proposal ], :create?` first;
    - load the lead through `policy_scope([ :admin, Lead ])`;
    - an archived lead redirects to the lead's page with the archived-parent
      alert;
    - `create` builds with `Proposal.draft_for(lead, created_by: Current.user)`,
      assigns the permitted params, and saves;
    - on success, redirect to the preview with "Saved draft proposal.";
    - on failure, render with `:unprocessable_content`.
  - Add `#edit` and `#update` to `Admin::ProposalsController`. Update calls
    `@proposal.update_draft(proposal_params)`. On success, redirect to the
    preview with "Saved #{title}." On failure, render `:edit` with
    `:unprocessable_content`.
  - Add `app/controllers/concerns/admin/proposal_form.rb`, holding the one
    `proposal_params` method (Data / contracts lists the permitted keys), and
    a method that builds a blank line when the proposal has no kept lines.
    The three form controllers share it.
  - Add these views:
    - `admin/proposals/_form.html.erb`, with fieldsets and legends for
      Recipient, Project, Commercial terms, Line items, Tax and Terms;
      `billing_model` and `currency` are selects; `expires_on` is a
      `date_field`;
    - `admin/proposals/_item_fields.html.erb`, one line in a fieldset whose
      legend reads "Line N", with Description, Quantity (hint: "Hours, for
      hourly proposals"), Unit amount and the saved amount, plus a hidden
      `id` and `_destroy`;
    - `admin/proposals/new.html.erb`, rendered by both new actions;
    - `admin/proposals/edit.html.erb`;
    - a Totals block showing the saved subtotal, tax and total.

    Line fields carry no HTML `required`, so an untouched blank line never
    blocks a submit. The server ignores it through `reject_if: :all_blank`.
  - Error summary: build its items in the helper `proposal_error_items(proposal)`:
    - the proposal's own errors first;
    - then, for each line, "Line N: <message>", linked to that line's field
      id, using the same order and child index as `fields_for` renders;
    - render it with `components/error_summary`.

    Each line's inline errors come from its own object through the form
    builder.
  - When a failed save is re-rendered:
    - lines marked for destruction stay in the form, hidden, with
      `_destroy` set to `1`;
    - typed values (unit amount, quantity, tax rate) come back exactly as
      typed.
  - Lead page:
    - add `admin/leads/_proposals.html.erb`, a "Proposals" section after the
      Enquiry card;
    - it lists title (linked), status, total and updated, with a "Draft
      proposal" button when `create?` passes and the lead isn't archived,
      and an empty state otherwise;
    - render it only when `policy([ :admin, Proposal ]).index?`;
    - `Admin::LeadPage#prepare_lead_page` loads `@proposals` (newest first)
      only for those users, so the view runs no queries.
  - The show page's Edit button is hidden while the parent is archived, with
    the note "Restore the lead to edit this draft."
  - **Done when:**
    - `bundle exec rspec spec/requests/admin/leads/proposals_spec.rb spec/requests/admin/proposals_spec.rb spec/requests/admin/leads_spec.rb`
      passes;
    - the new form prefills the recipient from the lead and the currency
      from `Currency.default_for(lead.country)`;
    - create and update save lines and stored totals, and a blank line is
      ignored;
    - posted `subtotal_cents`, `tax_cents`, `total_cents`, `amount_cents`,
      `position`, `status`, `lead_id`, `client_organization_id` and
      `created_by_id` have no effect;
    - `_destroy` removes a line and the totals are recalculated;
    - a line id from another proposal gives 404;
    - invalid input gives 422 with "Line N:" summary links and the typed
      values kept;
    - an archived lead redirects on new and is refused on create and update;
    - base staff get 403;
    - the lead page shows the section to the administrator and
      `world.staff_leads`, and hides it from base staff assigned to the lead;
    - the lead page's query count stays the same when proposals are added.

- [x] 4. **Organisation Proposals tab.**
  - Add `resources :proposals, only: %i[ index new create ]` inside the
    `scope module: :client_organizations` block.
  - Add `app/controllers/admin/client_organizations/proposals_controller.rb`:
    - `index` authorizes `[ :admin, Proposal ], :index?`; `new` and `create`
      authorize `:create?`;
    - load the organisation through
      `policy_scope([ :admin, ClientOrganization ])`;
    - load its proposals through `policy_scope([ :admin, Proposal ])` limited
      to that organisation, newest first;
    - `new` and `create` mirror the lead controller and use
      `Proposal.draft_for(organization, ...)`. The currency defaults to the
      organisation's `default_currency`, and the recipient starts blank.
  - Add `admin/client_organizations/proposals/index.html.erb`, using the
    shared header with `current: "Proposals"`. It shows the same columns as
    the lead section, a "Draft proposal" button when allowed and the
    organisation isn't archived, and an empty state.
  - In `admin/client_organizations/_header.html.erb`, add a "Proposals" tab
    shown only when `policy([ :admin, Proposal ]).index?`, because feature 24
    opens organisations to project staff.
  - **Done when:** `bundle exec rspec spec/requests/admin/client_organization_proposals_spec.rb`
    passes, covering:
    - the access matrix;
    - another organisation's id, or an unknown one, gives 404;
    - currency and recipient defaults;
    - an archived organisation redirects on new and is refused on create;
    - the tab appears;
    - the query count stays the same when proposals are added.

- [x] 5. **`line-items` controller and browser journey.**
  - Add `app/javascript/controllers/line_items_controller.js`, which is
    eager-loaded through `pin_all_from`. It does five things:
    - **Add line.** A `<button type="button">` clones a `<template>` that
      holds `_item_fields` with a placeholder child index, which is replaced
      with a unique number. Focus moves to the new line's Description.
    - **Remove line.** Each line has a "Remove line" button. A saved line
      sets its `_destroy` to `1` and is hidden; a new line is removed from
      the page. Focus moves to the next line's Description, or to Add line
      when none is left.
    - **Renumber.** The "Line N" legends of the visible lines are renumbered
      after each add or remove.
    - **Preview.** Each line's amount, the subtotal, tax and total update as
      quantity, unit amount, tax rate or currency change. The maths uses
      `BigInt` and matches the server exactly (Data / contracts). A line
      with an incomplete or invalid value shows "—" and is left out.
      Amounts read like `money`: `NZD 1,250.00`.
    - **Label.** The preview block reads "Preview: recalculated when you
      save". It is not a live region, so typing doesn't trigger
      announcements.
  - Add `spec/system/proposal_builder_spec.rb`, with JavaScript:
    - an administrator opens a lead and selects "Draft proposal";
    - fills in the fields and adds three lines of quantity 1 at `100.03`;
    - sets the tax rate to 15 and the label to GST;
    - the preview shows `NZD 300.09`, `NZD 45.00` and `NZD 345.09`;
    - removes one line and the preview updates;
    - saves, and the preview page shows the server's totals;
    - edits again, removes a saved line, saves, and the totals are
      recalculated;
    - Add line moves focus to the new Description;
    - `expect_wcag_clean` passes on the form and on the preview page.
  - **Done when:**
    - `bin/rails tailwindcss:build`, then
      `bundle exec rspec spec/system/proposal_builder_spec.rb`, passes;
    - `bundle exec rspec`, `bin/rubocop` and `bin/brakeman --no-pager` pass.

## Files / areas

- **New:**
  - `db/migrate/<timestamp>_create_proposals.rb`
  - `app/models/proposal.rb`, `app/models/proposal_item.rb`
  - `app/policies/admin/proposal_policy.rb`
  - `app/controllers/admin/proposals_controller.rb`
  - `app/controllers/admin/leads/proposals_controller.rb`
  - `app/controllers/admin/client_organizations/proposals_controller.rb`
  - `app/controllers/concerns/admin/proposal_form.rb`
  - `app/helpers/proposals_helper.rb`
  - `app/views/admin/proposals/` (`index`, `show`, `new`, `edit`, `_form`,
    `_item_fields`, and `_list`, the table shared by the list, the lead
    section and the organisation tab; the totals block is written inline in
    `show` and `_form` rather than as a `_totals` partial)
  - `app/views/admin/leads/_proposals.html.erb`
  - `app/views/admin/client_organizations/proposals/index.html.erb`
  - `app/javascript/controllers/line_items_controller.js`
- **Changed:**
  - `config/routes.rb`
  - `app/models/lead.rb`, `app/models/client_organization.rb`
  - `app/controllers/concerns/admin/lead_page.rb`
  - `app/views/admin/leads/show.html.erb`
  - `app/views/admin/client_organizations/_header.html.erb`
  - `app/views/layouts/admin.html.erb`
  - `config/locales/en.yml`
  - `db/schema.rb`
  - `docs/authorization.md`, `docs/database-schema.md`
- **Reused, unchanged:**
  - `Rounding.half_up`, `Currency::CODES`, `Currency.default_for`
  - `MoneyHelper#money`, `components/amount`
  - `components/table`, `tabs`, `pagination`, `empty_state`, `card`,
    `breadcrumbs`, `error_summary`, `button`
  - `TechDriveFormBuilder`, `status_badge` (draft is `badge-ghost`)
  - the route-walk spec, which picks up new routes on its own
- **Specs:**
  - `spec/models/proposal_spec.rb`, `spec/models/proposal_item_spec.rb`
  - `spec/policies/admin/proposal_policy_spec.rb`
  - `spec/requests/admin/proposals_spec.rb`
  - `spec/requests/admin/leads/proposals_spec.rb`
  - `spec/requests/admin/client_organization_proposals_spec.rb`
  - `spec/requests/admin/leads_spec.rb`, extended
  - `spec/system/proposal_builder_spec.rb`
  - factories for both models

## Data / contracts

### `proposals` (21b columns)

All money is `bigint` cents. Primary keys are UUIDs (`gen_random_uuid()`),
foreign keys are real with RESTRICT, and the table has timestamps.

| Column | Type | Rules |
|---|---|---|
| lead_id | uuid | FK -> leads, indexed |
| client_organization_id | uuid | FK -> client_organizations, indexed |
| title | string, not null | 1 to 150 characters |
| recipient_name | string, not null | 1 to 100 characters |
| recipient_email | string, not null | up to 255 characters, email format, stripped and lowercased |
| scope, deliverables, timeline | text | up to 10,000 characters each |
| billing_model | string, not null | check `fixed_price`, `milestone`, `hourly`; no preselected value in the form |
| currency | string, not null | check `IN ('NZD','USD')`, like `client_organizations.default_currency` |
| subtotal_cents, tax_cents, total_cents | bigint, not null | default 0, check `>= 0` |
| tax_rate_bps | integer | check `0..10000`; null means no tax |
| tax_label | string | up to 50 characters; present exactly when `tax_rate_bps` is present |
| payment_terms | text | up to 10,000 characters |
| terms_and_conditions | text | up to 20,000 characters |
| expires_on | date | optional on a draft (22 requires it at issue) |
| status | string, not null | default `draft`; check `proposals_status_check` is `status = 'draft'` in 21b, and 22 widens it to the six PRD statuses with the issued-document check |
| created_by_id | uuid, not null | FK -> users, indexed; always `Current.user` |

The check `proposals_party_check` requires
`lead_id IS NOT NULL OR client_organization_id IS NOT NULL` (A-08). Drafts in
21b set exactly one of the two.

### `proposal_items`

| Column | Type | Rules |
|---|---|---|
| proposal_id | uuid, not null | FK `ON DELETE CASCADE` |
| position | integer, not null | renumbered 1..n on every save, in display order (saved lines by position, then new lines); index `(proposal_id, position)`, not unique |
| description | string, not null | 1 to 500 characters |
| quantity | decimal(10,2), not null | check `> 0` |
| unit_amount_cents | bigint, not null | check `>= 0` |
| amount_cents | bigint, not null | `Rounding.half_up(quantity * unit_amount_cents)` |

`Proposal has_many :proposal_items, -> { order(:position) }`, with
`accepts_nested_attributes_for :proposal_items, allow_destroy: true, reject_if: :all_blank`.
Rails looks up a nested line id only within the proposal, so another
proposal's id raises `RecordNotFound`, which gives 404.

### Defaults from `draft_for`

| Field | From a lead | From an organisation |
|---|---|---|
| Owner column | `lead_id` | `client_organization_id` |
| `recipient_name` / `recipient_email` | the lead's `contact_name` / `email` | blank |
| `currency` | `Currency.default_for(lead.country)` | `organization.default_currency` |

Every other field starts blank, including the tax. No agency default exists
until feature 35, and OD-07 leaves GST treatment unresolved. Staff can change
the currency while the proposal is a draft. Changing it relabels the amounts
and never converts them.

### Form values

- **`ProposalItem#unit_amount`** (String).
  - Accepts, after stripping, digits with optional comma thousands
    separators and at most 2 decimals, such as `1250`, `1,250.5` or
    `1250.05`.
  - It is converted to cents with string and Integer or BigDecimal maths,
    never Float.
  - Anything else gets "must be an amount like 1250.00".
  - Reading it gives the typed text after a failed save, otherwise the saved
    cents as `1250.00`.
- **`quantity`**.
  - The raw input must match `\A\d+(\.\d{1,2})?\z` after stripping.
  - More than 2 decimals is refused ("can have at most 2 decimal places"),
    never rounded.
  - It must be greater than 0 and at most 99,999,999.99, which fits
    decimal(10,2).
- **`Proposal#tax_rate_percent`** (String).
  - Blank sets `tax_rate_bps` to null.
  - Otherwise it must be a number from 0 to 100 with at most 2 decimals,
    and bps is the percentage times 100, exactly.
  - Reading it back: 1500 gives `15`, 1250 gives `12.5`, 1525 gives
    `15.25`, and 0 gives `0`.
  - A rate of 0 with a label (for example "GST 0%") is allowed and means
    zero-rated.
- **Ceiling.** `Proposal::MAX_AMOUNT_CENTS = 100_000_000_000_000` (one
  trillion, 1,000,000,000,000.00). `unit_amount_cents`, each `amount_cents`
  and `total_cents` must not exceed it ("is too large"). Ruby works out the
  values exactly before validation, so oversized input is a validation
  error, never a `bigint` overflow (500). This guards storage only; it is not
  a business limit.
- **Normalisation.** Text is stripped, NUL characters are removed (Postgres
  refuses them), and optional text that is blank becomes null.

### Calculation

This runs in `before_validation` on every save, from the lines being kept:

- each line: `amount_cents = Rounding.half_up(quantity * unit_amount_cents)`;
- `subtotal_cents` = the sum of the kept lines' `amount_cents`;
- `tax_cents` = the sum, over each kept line, of
  `Rounding.half_up(Rational(amount_cents * tax_rate_bps, 10_000))`, or 0
  without a rate. Tax is worked out per line, with half-up rounding
  (`docs/architecture.md` risk table, `docs/testing-strategy.md` money
  maths);
- `total_cents = subtotal_cents + tax_cents`.

Worked examples, which the specs must include:

| Lines | Tax | Subtotal | Tax cents | Total |
|---|---|---|---|---|
| 1.5 x 33,333 c | none | 50,000 (49,999.5 rounds up) | 0 | 50,000 |
| 2.25 x 10,001 c | none | 22,502 (22,502.25 rounds down) | 0 | 22,502 |
| 0.5 x 1 c | none | 1 | 0 | 1 |
| 3 lines of 1 x 10,003 c | 1500 bps | 30,009 | 4,500 (1,500.45 each, rounded per line; on the subtotal it would be 4,501) | 34,509 (`NZD 345.09`) |
| 1 x 10,010 c | 1500 bps | 10,010 | 1,502 (1,501.5 rounds up) | 11,512 |
| no lines | 1500 bps | 0 | 0 | 0 |

### Saving and integrity

- Create uses `save`. Update uses `update_draft`, which is
  `with_lock { assign_attributes(attrs); save }`. Two saves of the same draft
  therefore run one after the other, and the stored totals always match the
  stored lines. The later save wins for text fields.
- **Archived parent.** While the lead is archived, or the organisation's
  status is `archived`, a save adds a base error:
  - "Restore this lead before drafting or editing its proposals.", or
  - "Restore this client before drafting or editing its proposals."

  The "Draft proposal" buttons are hidden, and `new` redirects to the parent
  with that message as the alert. An `inactive` organisation, or a lead that
  is lost or won, can still have drafts.

### Permitted params

`params.expect(proposal: [ ... ])` accepts only:

- `title`, `recipient_name`, `recipient_email`;
- `scope`, `deliverables`, `timeline`;
- `billing_model`, `currency`;
- `tax_rate_percent`, `tax_label`;
- `payment_terms`, `terms_and_conditions`, `expires_on`;
- `proposal_items_attributes: [ [ :id, :description, :quantity, :unit_amount, :_destroy ] ]`.

Totals, `amount_cents`, `unit_amount_cents`, `position`, `status`,
`lead_id`, `client_organization_id` and `created_by_id` are never taken from
params.

### Routes and authorization

| Verb and path | Action | Policy method |
|---|---|---|
| GET `/admin/proposals` | `admin/proposals#index` | `index?` |
| GET `/admin/proposals/:id` | `admin/proposals#show` | `show?` |
| GET `/admin/proposals/:id/edit`, PATCH `/admin/proposals/:id` | `admin/proposals#edit`, `#update` | `update?` |
| GET `/admin/leads/:lead_id/proposals/new`, POST `/admin/leads/:lead_id/proposals` | `admin/leads/proposals#new`, `#create` | `create?` |
| GET `/admin/clients/:client_organization_id/proposals` | `admin/client_organizations/proposals#index` | `index?` |
| GET `.../clients/:client_organization_id/proposals/new`, POST `.../proposals` | `admin/client_organizations/proposals#new`, `#create` | `create?` |

- **`Admin::ProposalPolicy`.** `index?`, `show?`, `create?` and `update?` are
  each `user.staff_can?(:manage_leads)`. The scope is `scope.all` for those
  users and `scope.none` otherwise.
- Every controller authorizes the class before any lookup, so staff without
  the flag always get 403, never 404.
- Records load only through policy scopes or a parent loaded through one. An
  id that is unknown or outside the scope gives 404.
- Client users get 403, and signed-out visitors are sent to sign in, as the
  route walk already checks.

### Rendering and states

- All user text renders as escaped text; long text keeps its line breaks
  through CSS.
- Amounts always show their code, through `components/amount` or `money`.
  The list never adds amounts from different currencies together.
- **Empty.** The list, the lead section, the organisation tab and the
  preview's line items each have an empty state.
- **Invalid.** The form is re-rendered with 422:
  - the error summary is autofocused, with "Line N:" links;
  - inline errors are tied to their fields through `aria-describedby` by the
    builder;
  - typed values are kept.
- **Denied.** 403 or 404 as above.
- **Unexpected errors** use the standard error pages.
- **Loading** uses Turbo's progress bar; there is no custom spinner.

## Testing

- **Commands.**
  - `bundle exec rspec <files>` for each step's specs.
  - Step 5 runs `bin/rails tailwindcss:build` before the system spec.
  - The full suite (`bundle exec rspec`), `bin/rubocop` and
    `bin/brakeman --no-pager` run at the end.
- **Logic** (model specs): parsing, maths, ceiling, normalisation, defaults,
  the archived refusal, renumbering and database checks. This is the gated
  logic.
- **Policy spec**: the administrator, `world.staff_leads`, base staff and a
  client owner, against every action and the scope.
- **Request specs**: access, 404s, ignored params, nested-id scoping, 422
  re-renders, archived parents, escaped text, and query counts that fail if a
  preload is removed (`blueprint/context/coding-standards.md`, Database).
- **One system spec**, for the JavaScript builder and accessibility
  (`expect_wcag_clean`).
- **Baseline.** `AGENTS.md` declares no separate Verify command. The full
  suite on `main` at `a07a584`, before step 1, gave 1509 examples, 0 failures.

## Notes for the AI

- **Money.**
  - Never use Float for money, quantities or rates: parse strings exactly
    and round only with `Rounding.half_up`.
  - The JavaScript preview is a convenience; the server's numbers are the
    record.
  - Keep the JavaScript maths in `BigInt`. `Number` loses precision above
    2^53, and quantity in hundredths times unit cents can exceed that.
- **Tax** is one rate and label per proposal (`docs/database-schema.md`),
  applied to each line and rounded per line. Per-line rates belong to invoice
  items (A-09, feature 35); don't add them here.
- **Keep later features out.**
  - No issue columns, number or snapshot (22).
  - No milestone fields or UI, though `billing_model` may be `milestone`
    (21c).
  - No PDF (21d).
  - No audit, lead activity or notification for drafts.
- **Services.** `app/services/` is only for workflows that span several
  models. Drafting is one aggregate (a proposal and its lines), so the
  logic lives in the models.
- **Status check.** The database allows only `draft` in 21b. 22 replaces the
  check and adds the issued-document check together with `number` and
  `snapshot`, and it makes non-drafts read-only. That is why there is no
  status guard in the policy yet.
- **Re-rendering after a failed save.** Use `status: :unprocessable_content`,
  as the repository does, and keep removed lines removed.
- **Verify policy scope.** `verify_policy_scoped` runs on every `index`, so
  the organisation tab must call `policy_scope([ :admin, Proposal ])`, not
  only `@organization.proposals`.
- **Choices made here** (reversible, with no persisted-data consequence
  beyond what is stated):
  - there is no default tax;
  - organisation drafts start with a blank recipient;
  - archived parents block drafting and editing, matching the lead's
    "restore first" rule;
  - removing lines needs JavaScript. Without it the form still saves edits
    and adds one line per save.

## Evidence

Recorded by `/implement` on 2026-12-12, on `feature/proposal-drafts-and-line-items`.

- Step checks, each passing when run: the model specs (44 examples), the
  policy, proposal request and route-walk specs, the lead proposal and lead
  specs, the organisation proposal and client specs, and
  `spec/system/proposal_builder_spec.rb` (2 examples, with `expect_wcag_clean`
  on the form, the edit form and the preview page).
- The list's query-count spec fails when its `preload` is removed (expected 9,
  got 12), and passes again once restored.
- Final gate: `bundle exec rspec` gave 1668 examples, 0 failures.
  `bin/rubocop` inspected 361 files with no offenses.
  `bin/brakeman --no-pager` found 0 errors and 0 security warnings.
- Quality gates: audit and check are `manual` and were not requested.
  Independent review is `when-sensitive`, and this work is sensitive (a new
  authorization policy, a migration, and recipient contact details), so it is
  selected. Try guide is `when-testable`, and a safe UI path exists.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":32874,"specSha256":"6fbad8f3856d6bb411eaa041b88b65d604f5090267e6da93931b9cc0619f52f3","branch":"refs/heads/feature/proposal-drafts-and-line-items","head":"481810966e7388b3ce7ce0e66dad9ed628dda75b","baseRef":"refs/heads/main","baseCommit":"a07a584475f3719a0b92090a84e8139598c4f303","sourceTree":"8b1e187c60272daa23fd644b85e1711f23f3146b","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** 481810966e7388b3ce7ce0e66dad9ed628dda75b
**Base commit:** a07a584475f3719a0b92090a84e8139598c4f303
**Base ref:** origin/main
**Spec hash:** 6fbad8f3856d6bb411eaa041b88b65d604f5090267e6da93931b9cc0619f52f3
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-12-12T10:51:38Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-12T11:04:10Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base origin/main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 --untracked-files=all`: pass (target, merge base and spec hash match the request; spec tracked, so no snapshot; only `blueprint/context/review.md` differed from the target)
- `bundle exec rspec`: pass (1668 examples, 0 failures, including `spec/system/proposal_builder_spec.rb`)
- `bin/rubocop`: pass (361 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 errors, 0 security warnings)
- `bundle exec rspec <scratchpad>/stale_line_spec.rb`: pass (2 examples; a scratch probe outside the repo, confirming F-49 and the line touch on create)
- `bin/rails tailwindcss:build`: unavailable (not run; the system specs used the existing git-ignored build from 2026-12-12 23:43 local time, after the views were written)
- `bin/bundler-audit`: unavailable (not run; may fetch its advisory database; the delta changes no `Gemfile` or `Gemfile.lock`)
- `bin/importmap audit`: unavailable (not run; network-backed; the delta changes no importmap pin)
- `bin/ci`: unavailable (not run as one command, because its setup step prepares databases; its RuboCop, Brakeman and RSpec steps were run individually above)

## Evidence

- Delta `a07a584..4818109`: 42 files, +2952/-17, reviewed in full against spec 21b: migration and schema, `Proposal` and `ProposalItem`, `Admin::ProposalPolicy`, three controllers and `Admin::ProposalForm`, `ProposalsHelper`, the new and changed views and layout, `line_items_controller.js`, routes, locale, both docs, factories and every new or changed spec.
- Authorization: each new controller authorizes the `Proposal` class in a `before_action` before any lookup, so staff without `can_manage_leads` get 403 even for unknown ids (specced). Proposals load only through `Admin::ProposalPolicy::Scope`, leads through `Admin::LeadPolicy::Scope` and organisations through `Admin::ClientOrganizationPolicy::Scope`. A line id resolves only among the proposal's own lines, so another proposal's line answers 404 (specced). The sidebar item, the lead-page section and the organisation tab are each gated on `index?`.
- Input: `params.expect(proposal: ATTRIBUTES)` permits only the spec's keys. Posted totals, amounts, positions, status, owner and author have no effect (specced on create and update). Unit amount, quantity and tax rate are parsed from text with anchored ASCII patterns and Integer, BigDecimal or Rational maths, never Float. The storage ceiling is checked before insert, NUL characters are removed, and years outside 1 to 9999 are refused.
- Output: all user text renders through ERB escaping, with no `html_safe` or `raw` in the delta, and the `<script>` examples pass for the list and the preview. `mail_to` URL-encodes the validated email. The Stimulus controller writes only `textContent` and clones a server-rendered `<template>` that holds no user data.
- Money maths: the server (`Rounding.half_up`) and the JavaScript (`halfUp` in BigInt) both round each line half up and work tax out per line, with the same formats and ceilings. All six worked examples in the spec are covered by the model specs, and the system spec checks the preview's `NZD 300.09` / `45.00` / `345.09`.
- Integrity: `update_draft` takes the row lock, reloads, assigns and saves in one transaction. Totals are recomputed from the kept lines in `before_validation`, and lines are numbered saved-by-position, then new. Every database check in the spec exists in `db/schema.rb` and is specced with `update_columns`.
- Performance: the list is paginated at 25 with `preload(:lead, :client_organization)` and a query-count spec. The preview preloads its lines. The lead page and the organisation tab load proposals once and read no per-row association. Foreign keys are indexed, and `proposal_items(proposal_id, position)` serves the line lookup.
- Tests: the model, policy, three request, extended lead and dashboard specs, and the system spec with `expect_wcag_clean`, cover each step's "Done when" list. The delta has no skipped, focused or placeholder examples.
- Existing entries F-26, F-37, F-41, F-44 and F-45 cite files the delta touched. They were re-examined, are unchanged by it, and stay open (see ledger).

## Findings

- F-49 [P3] open - A second edit of a draft answers 404 and loses its changes when an earlier save removed one of its lines (new; needs a decision)
- F-50 [P3] open - The new-proposal page's top bar says "Proposals" while its sidebar and breadcrumbs say Leads or Clients (new; consistency only)
- F-51 [P3] open - `Proposal#party` is never called (new; dead code)
- No P0 or P1 finding is open or fixed. The earlier P3 entries F-19 to F-48 from previous features are unchanged in status.

## Remaining risk

- Check was not required and was not run. No dev server was started, so the builder was exercised only through the request and system specs.
- `bin/rails tailwindcss:build` was not rerun by the reviewer. The system specs passed against the existing build.
- `bin/bundler-audit` and `bin/importmap audit` were not run because they are network-backed. The delta adds no gem or importmap pin.
- `bin/ci` was not run as one command. Its RuboCop, Brakeman and RSpec steps were run individually.
- A line's "Amount is too large" error (at the one-trillion storage ceiling) appears in the error summary, linked to the unit amount field, but not inline beside it. This is unreachable at realistic amounts and is not recorded as a finding.

## Try it now

Run or do:

1. Run `bin/rails db:migrate` if your development database hasn't run this feature's migration yet. Start the app yourself with `bin/dev`, then sign in at http://localhost:3000/login with your administrator account.
2. Open **Leads**, open any lead, and select **Draft proposal** in its Proposals section.
3. Enter a title and choose a billing model. Fill the first line with Description `Design`, Quantity `1`, Unit amount `100.03`. Select **Add line** twice and fill both new lines the same way. Set Tax rate (%) to `15` and Tax label to `GST`.
4. Select **Save draft**.

Expected:

- Before you save, the Totals preview shows Subtotal `NZD 300.09`, `GST (15%)` `NZD 45.00` and Total `NZD 345.09`. For a lead outside New Zealand it shows `USD`.
- After you save, you see the toast "Saved draft proposal.", and the preview page shows the same three totals.

This proves: drafting from a lead, the live line preview, and that the server works tax out per line. Taxed on the subtotal, it would come to 45.01.

You need at least one lead in your development data. If there isn't one, submit an enquiry at `/contact` first.
