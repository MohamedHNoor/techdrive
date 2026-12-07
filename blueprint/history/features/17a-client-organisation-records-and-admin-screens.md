# Feature: Client organisation records and admin screens

**From build-plan:** feature 17a
**Build attempt:** 1
**Status:** verified
**Branch:** feature/client-organisation-records-and-admin-screens

## Goal

Administrators, and staff with `can_manage_leads`, can keep a full record of
each client organisation in `/admin/clients`:
- add, edit, archive and restore organisations;
- browse current and archived ones;
- open an overview page with a Profile tab and a read-only Contacts tab.

This feature completes the `client_organizations` and `organization_memberships`
columns from `docs/database-schema.md` (P3-02). It also builds the responsive
table and tabs components (the table and tabs part of P3-01) that later lists
reuse. Inviting and managing contacts is feature 17b.

## In scope

- **Schema.**
  - `client_organizations` gains:
    - `billing_email`, `phone`;
    - `address_line1`, `address_line2`, `city`, `region`, `postal_code`;
    - `tax_identifier`, `notes`, `archived_at`.
  - A check constraint keeps `archived_at` set exactly when `status` is `archived`.
  - `organization_memberships` gains `invited_by_id` (FK to users, indexed). 17b fills it in.
- **Model.**
  - `ClientOrganization` normalizes and validates the new fields and checks
    that the country is in the list.
  - `archive!` and `restore!` are idempotent and are the only way in or out of
    `archived`.
  - A forged `archived` status, or a status that disagrees with `archived_at`,
    is a validation error, never a database error.
- **Authorization.** `Admin::ClientOrganizationPolicy`:
  - Administrators and staff with `can_manage_leads` can list, view, create,
    edit, archive and restore.
  - Other staff get 403.
  - Clients get 403 through the admin area gate.
- **Client list `/admin/clients`.**
  - Tabs: "Current" (active and inactive) and "Archived".
  - Columns: name (links to the overview), country, default currency, status
    badge and the number of active contacts.
  - Sorted by name, ignoring case.
  - An "Add client" action.
  - Empty states for both tabs.
  - No search or pagination: pagination arrives with Pagy in feature 18.
- **Add and edit forms.**
  - Fields: organisation name, country (the searchable select from 16a),
    default currency, billing email, phone, five address fields, tax
    identifier and internal notes.
  - Status (active or inactive) appears on edit, and only when the organisation
    is not archived.
  - A new organisation's currency can be left as "Based on country" (A-03: NZD
    for New Zealand, USD otherwise).
  - Errors use the error summary and inline errors.
- **Overview `/admin/clients/:id`.**
  - Header: name, status badge, Edit, and Archive (with a confirmation) or Restore.
  - Tabs: "Profile" and "Contacts".
  - Profile lists every field. "Not given" stands in for blanks.
  - Notes are shown as escaped text with their line breaks kept, labelled "Internal notes".
- **Contacts tab `/admin/clients/:id/contacts`.**
  - Read-only list of the organisation's memberships, active and deactivated.
  - Each row shows: name, email, role, Billing contact and Approver flags, and
    a status badge ("Deactivated" when the membership or the account is
    deactivated, otherwise the account's "Invited" or "Active").
  - Owners are listed first, then the rest by name.
  - Empty state when there are none.
- **Sidebar.** The dimmed "Clients · Soon" item becomes a live link for users
  the policy admits, marked current on every client screen.
- **Components.**
  - `components/_table`: a real table from `md` up, a card list below it,
    built from one column definition array (docs/design-system.md §7.1).
  - `components/_tabs`: links inside a labelled `nav`, with `aria-current` on
    the current tab.
- **Status badges.** `inactive` and `archived` join the neutral `badge-ghost` group.
- **Error and loading states.** Refused requests answer 403. Unknown ids answer 404.
  Unexpected errors use the standard error pages. There is no asynchronous
  loading state, because every screen is a full server render.
- **Docs.**
  - `docs/authorization.md`: the client organisation rows.
  - `docs/design-system.md`: the component rows and the badge table.
  - `docs/database-schema.md`: the new constraint and index.

## Out of scope

- **Contacts (17b):** inviting them, changing roles or flags, deactivating them, resending invitations.
- **Search and pagination of the list:** Pagy arrives in 18 (ADR-020).
- **Overview tabs that need later features:** proposals (21), projects (24), invoices (35), files (28).
- **Staff access through their projects:** organisations of a staff member's projects open to them in 24.
- **Locking the currency once terms are agreed:** that rule arrives with the
  proposals and projects that agree terms (21, 24).
- **Converting a won lead into an organisation:** feature 23.
- **Hard delete:** organisations are archived, never deleted.
- **Audit events for organisation records:** the catalogue in
  `docs/authorization.md` §7 lists none. 17b records `organization_membership.changed`.
- **Pagination, timeline, amount and `money` components:** they move to 18 and 21 (build-plan split, 2026-12-07).
- **Converting the existing card lists to the table component:** enquiries,
  team and the email log keep their card lists.

## Build loop

`workflow.stepReview` is `feature`, so build every step in order without pausing,
then present one review packet. `workflow.checkpointCommits` is `disabled`.
Run the narrowest useful spec while iterating. Run `bin/ci` once after the last
step. `/complete` makes the feature commit. The build-plan split and the
overview's split note and source hash are already in the working tree and land
in that commit.

## Build steps

- [x] **1. Schema, model and badges.**
  - Add the migration from Data / contracts. It backfills `archived_at` for any
    `archived` row before adding the constraint, and rolls back cleanly.
  - Extend `ClientOrganization`:
    - normalizations and validations;
    - `archive!` and `restore!`;
    - the status and `archived_at` agreement check;
    - `country_name`;
    - the `current` and `name_order` scopes.
  - Add `belongs_to :invited_by` to `OrganizationMembership`.
  - Map `inactive` and `archived` in `StatusBadgeHelper`.
  - Extend the factories with an `:archived` trait.
  - **Done when:**
    - `bin/rails db:migrate`, then `db:rollback`, then `db:migrate` succeeds, and
      `db/schema.rb` shows the columns, the check constraint and the index;
    - `spec/models/client_organization_spec.rb`, `spec/models/organization_membership_spec.rb`
      and `spec/helpers/status_badge_helper_spec.rb` pass, with the new examples
      listed under Testing.
- [x] **2. Table and tabs components.**
  - Add `components/_table` and `components/_tabs` per Data / contracts.
  - Add their view specs.
  - Update the component rows in `docs/design-system.md` §7 and §7.1.
  - **Done when:** `spec/views/components/table_spec.rb` and `spec/views/components/tabs_spec.rb`
    pass, covering the table markup, the card list, escaping, `aria-current` and the nav label.
- [x] **3. Policy, routes, list, overview and contacts tab.**
  - Add `Admin::ClientOrganizationPolicy` and the routes.
  - Add `Admin::ClientOrganizationsController#index` and `#show`, and
    `Admin::ClientOrganizations::ContactsController#index`, with their views
    built on the two components.
  - Make the sidebar's "Clients" item a live link.
  - Update `spec/requests/admin/dashboards_spec.rb` for the new sidebar link.
  - **Done when:**
    - the request specs for list, overview and contacts pass, including 403
      for staff without the flag and 404 for an unknown id;
    - the policy spec passes;
    - the route walk passes for the new routes;
    - the dashboard sidebar spec passes.
- [x] **4. Add, edit, archive and restore.**
  - Add `new`, `create`, `edit` and `update`, plus
    `Admin::ClientOrganizations::ArchivesController#create` and `#destroy`,
    with the forms, flash messages and confirmation.
  - **Done when:** the request specs for these actions pass, covering:
    - a valid create and update;
    - a 422 with the error summary for invalid input;
    - a forged `status: "archived"` and a forged status on an archived
      organisation, each refused with 422 and nothing saved;
    - archive, then restore, each applied once;
    - 403 for staff without the flag.
- [x] **5. Browser journey and docs.**
  - Add `spec/system/client_organizations_spec.rb` (with axe).
  - Update the client organisation rows in `docs/authorization.md` §3.1, and
    the constraint and index notes in `docs/database-schema.md`.
  - **Done when:** the system spec passes and `bin/ci` passes in full.
- [x] **6. Repair F-36: a refused new client keeps "Based on country".**
  - Move the A-03 default from `before_validation` to `before_create`, so it
    runs only once the record is valid.
  - Skip the currency check for a new organisation whose currency is blank.
    An existing organisation still needs NZD or USD.
  - Mark F-36 `fixed` in `blueprint/context/findings.md`. Only a review pass closes it.
  - **Done when:**
    - the model spec shows that a refused create keeps the currency blank, that
      a blank country reports only the country error, and that an existing
      organisation still needs a currency;
    - the 422 request example expects "Based on country" still selected;
    - `bin/ci` passes in full.

## Files / areas

- `db/migrate/<timestamp>_complete_client_organizations.rb`, `db/schema.rb`
- `app/models/client_organization.rb`, `app/models/organization_membership.rb`
- `app/policies/admin/client_organization_policy.rb`
- `app/controllers/admin/client_organizations_controller.rb`
- `app/controllers/admin/client_organizations/archives_controller.rb`
- `app/controllers/admin/client_organizations/contacts_controller.rb`
- `app/views/admin/client_organizations/` (`index`, `show`, `new`, `edit`, `_form`, `_header`)
- `app/views/admin/client_organizations/contacts/index.html.erb`
- `app/views/components/_table.html.erb`, `app/views/components/_tabs.html.erb`
- `app/views/layouts/admin.html.erb` (sidebar item and section key)
- `app/helpers/status_badge_helper.rb`
- `config/routes.rb`
- `spec/factories/client_organizations.rb`
- Specs:
  - `spec/models/client_organization_spec.rb`, `spec/models/organization_membership_spec.rb`
  - `spec/policies/admin/client_organization_policy_spec.rb`
  - `spec/requests/admin/client_organizations_spec.rb`
  - `spec/requests/admin/client_organization_archives_spec.rb`
  - `spec/requests/admin/client_organization_contacts_spec.rb`
  - `spec/views/components/table_spec.rb`, `spec/views/components/tabs_spec.rb`
  - `spec/helpers/status_badge_helper_spec.rb`, `spec/requests/admin/dashboards_spec.rb`
  - `spec/system/client_organizations_spec.rb`
- `docs/authorization.md`, `docs/design-system.md`, `docs/database-schema.md`

## Data / contracts

**Migration `complete_client_organizations`**

| Table | Change |
|---|---|
| `client_organizations` | add `billing_email`, `phone`, `address_line1`, `address_line2`, `city`, `region`, `postal_code`, `tax_identifier` (all `string`, null allowed), `notes` (`text`), `archived_at` (`datetime`) |
| `client_organizations` | backfill `archived_at = updated_at WHERE status = 'archived'`, then add check `client_organizations_archived_check`: `(status = 'archived') = (archived_at IS NOT NULL)` |
| `organization_memberships` | `add_reference :invited_by, type: :uuid, foreign_key: { to_table: :users }, index: true` (null allowed) |

**`ClientOrganization`**

- **Normalizes:**
  - `name`: strip.
  - `billing_email`: strip, downcase, then blank becomes `nil`.
  - `phone`, the five address fields, `tax_identifier` and `notes`: strip, then
    blank becomes `nil`.
  - `country`: unchanged (strip, upcase).
- **Validates:**
  - `name`: present, at most 150 characters (as `Lead#company_name`).
  - `country`: in `Country.codes`, with the message "must be chosen from the list".
  - `default_currency`: NZD or USD. A new organisation may leave it blank: the
    A-03 default fills it in `before_create`, only once the record is valid. A
    refused form therefore keeps "Based on country" and reports no currency
    error (F-36).
  - `billing_email`: `URI::MailTo::EMAIL_REGEXP`, at most 255 characters, blank allowed.
  - `notes`: at most 5,000 characters (as `Lead#description`).
  - Status agreement: `archived` exactly when `archived_at` is present.
    Otherwise status gets the error "is changed with Archive and Restore".
- **`archive!`:** when the organisation is not archived, sets `status: "archived"`
  and `archived_at: Time.current`. Otherwise it does nothing. Returns true.
- **`restore!`:** when the organisation is archived, sets `status: "active"` and
  `archived_at: nil`. Otherwise it does nothing.
- **Scopes:**
  - `current`: `status IN ('active','inactive')`.
  - `name_order`: `order(Arel.sql("lower(name)"), :id)`, which uses the
    existing `lower(name)` index.
- **`country_name`:** `Country.name_for(country)`.
- **`has_many :organization_memberships`:** stays. There is no `dependent:`
  option, because records are never deleted.

**Params.**
- Create permits `name country default_currency billing_email phone
  address_line1 address_line2 city region postal_code tax_identifier notes`.
- Update permits the same list plus `status`.
- `archived_at` is never permitted.

**Routes (inside `namespace :admin`)**

```ruby
resources :client_organizations, path: "clients", only: %i[ index new create show edit update ] do
  scope module: :client_organizations do
    resource :archive, only: %i[ create destroy ]
    resources :contacts, only: :index
  end
end
```

| Request | Action | Result |
|---|---|---|
| `GET /admin/clients` | index | current organisations; `?status=archived` shows archived ones, any other value shows current |
| `GET /admin/clients/new`, `POST /admin/clients` | new, create | redirect to the overview, notice "Added <name>." |
| `GET /admin/clients/:id` | show | Profile tab |
| `GET /admin/clients/:id/edit`, `PATCH /admin/clients/:id` | edit, update | redirect to the overview, notice "Saved <name>." |
| `POST /admin/clients/:id/archive` | archive | redirect to the overview, notice "Archived <name>." |
| `DELETE /admin/clients/:id/archive` | restore | redirect to the overview, notice "Restored <name>." |
| `GET /admin/clients/:id/contacts` | contacts index | Contacts tab |

**Authorization**

| Policy method | Rule |
|---|---|
| `index?`, `show?` | `user.staff_can?(:manage_leads)` |
| `create?`, `update?` | `user.staff_can?(:manage_leads)` (archive and restore use `update?`) |
| `Scope#resolve` | `scope.all` with `can_manage_leads`, otherwise `scope.none`; feature 24 widens it to organisations of the staff member's projects |

- Every controller runs `before_action { authorize [ :admin, ClientOrganization ] }`
  with the right query (`index?`, `show?`, `create?` or `update?`) before any
  lookup. Refused staff therefore get 403, never 404.
- Records load only through `policy_scope([ :admin, ClientOrganization ])`.
- Contacts load through the organisation found in that scope, which also
  satisfies `verify_policy_scoped`.
- An unknown or out-of-scope id answers 404.

**Archive behaviour (decided in this spec; see the review handoff).**
- Archiving is an admin-side state. It hides the organisation from the Current
  tab and the dashboard count, and it does not change portal access. Contacts
  of an archived organisation can still sign in.
- Removing a person's access is 17b's per-contact deactivation.
- Archived organisations can still be viewed and edited (except status).
- `inactive` is a label the team chooses; it has no behaviour.
- The confirmation reads: "Archive <name>? It moves to the archived list. Its
  contacts can still sign in to the portal."

**`components/_table` locals**

- **Locals:**
  - `caption:` (required)
  - `rows:`
  - `columns:`: an array of `{ label:, primary: true|false, cell: ->(row) { ... } }`.
    Exactly one column is primary.
- **From `md` up:**
  - `<div class="hidden md:block overflow-x-auto">` holding a `<table class="table">`;
  - `<caption class="sr-only">`, a `<thead>` with `<th scope="col">`;
  - the primary cell is `<th scope="row">`, the others `<td>`.
- **Below `md`:** `<ul class="grid gap-3 md:hidden" aria-label="<caption>">`, one
  card `<li>` per row, in the existing card style: the primary cell as the
  title, the other columns as a `<dl>` of label and value pairs.
- **Cell content:** the caller's lambda returns escaped text or safe HTML that
  the caller built (for example `link_to`, `status_badge`). The component adds
  no `html_safe`.
- **Empty lists:** the component renders only rows; callers show
  `components/empty_state` when `rows` is empty.
- **Queries:** the component never queries the database; callers pass loaded rows.

**`components/_tabs` locals**

- `label:` (the `nav` `aria-label`), `items:` (`[[label, href], ...]`) and `current:` (a label).
- **Markup:** `<nav aria-label="..."><div class="tabs tabs-border">`, each
  item a link with `class="tab"`. The current one carries `tab-active` and
  `aria-current="page"`.
- **Why links, not the ARIA tab pattern:** each tab is its own URL and works
  without JavaScript. The ARIA tab pattern needs panels and arrow-key handling.
  Record this in the `docs/design-system.md` row.

**List query.** One query for the rows, with the active contact count as a subquery:

```sql
(SELECT count(*) FROM organization_memberships m
  WHERE m.client_organization_id = client_organizations.id AND m.deactivated_at IS NULL) AS contacts_count
```

**Contacts query.**
`organization_memberships.includes(:user).order(Arel.sql("role = 'owner' DESC")).merge(User.order(:name))`,
with no per-row query.

**Copy**
- **Page and section titles:**
  - list: "Clients";
  - list tabs: "Current" and "Archived";
  - overview tabs: "Profile" and "Contacts".
- **Actions:**
  - "Add client" (list button and the create form's submit);
  - "Save changes" (edit submit);
  - "Edit", "Archive", "Restore".
- **Empty states:**
  - Current: "No clients yet" with "Add client".
  - Archived: "No archived clients", with no action.
  - Contacts: "No contacts yet" (no action until 17b).
- **Form labels:**
  - "Organisation name", "Country", "Default currency".
  - Currency choices: "Based on country" on new only, then NZD and USD.
    Hint: "New Zealand clients default to NZD, everyone else to USD."
  - "Status" (Active or Inactive), "Billing email", "Phone".
  - "Address line 1", "Address line 2", "City", "Region", "Postcode".
  - "Tax identifier", with the hint "For example an NZBN or VAT number".
  - "Internal notes", with the hint "Only TechDrive staff see these."

## Testing

- **Model** (`spec/models/client_organization_spec.rb`):
  - normalizations, including blank to nil and the downcased billing email;
  - each validation, including a country outside the list;
  - the A-03 currency default on create; a refused create keeps the currency
    blank, a blank country reports only the country error, and an existing
    organisation still needs a currency (F-36);
  - `archive!` and `restore!`, each applied once, and timestamps under `freeze_time`;
  - a forged `archived` status without `archived_at`, and an archived record
    set back to active, are both invalid with the status error;
  - `update_columns(status: "archived")` raises `ActiveRecord::StatementInvalid`
    from the check constraint;
  - `current` and `name_order`.
- **Membership:** `invited_by` is optional and resolves to a user.
- **Badges:** `inactive` and `archived` map to `badge-ghost`.
- **Components** (view specs):
  - the table renders the caption, header cells, a `th[scope=row]` primary cell and the card list;
  - an injected `<script>` in a cell is escaped;
  - tabs render `nav[aria-label]` and exactly one `aria-current="page"`.
- **Policy:**
  - an administrator and staff with `can_manage_leads` are admitted;
  - staff without the flag, a deactivated staff member and a client are refused;
  - the scope returns all or none.
- **Requests:**
  - every action for an administrator and for staff with the flag;
  - 403 for staff without the flag on every action;
  - 404 for an unknown id;
  - list ordering ignores case and contact counts exclude deactivated memberships;
  - archived organisations appear only under `?status=archived`;
  - both empty states;
  - Profile shows "Not given", and notes with `<script>` and line breaks are
    escaped and kept;
  - the contacts tab orders owners first, shows the flags and the deactivated
    badge, and has an empty state;
  - the 422 form keeps answers, including "Based on country", and shows the error summary;
  - the forged-status cases;
  - archive and restore redirects and flashes.
  - Request specs see both the table and the card list (CSS is not applied),
    so scope selectors to `table` or the `ul` card list.
- **Route walk:** the new routes are walked automatically (signed out goes to
  sign in, a client gets 403).
- **Sidebar:**
  - `spec/requests/admin/dashboards_spec.rb` expects `[ "a", "Clients" ]` for
    the administrator and for staff with the flag;
  - it still expects the dimmed item for staff without the flag.
- **System** (`spec/system/client_organizations_spec.rb`, headless Chrome):
  - an administrator adds a client, choosing the country by searching, and
    lands on the overview;
  - they edit the phone, archive through the confirmation dialog, find the
    client under Archived, and restore it;
  - axe passes on the list, the form, the Profile tab and the Contacts tab.

## Notes for the AI

- Follow `Admin::StaffMembersController` and `Admin::EnquiriesController` for
  the `before_action` authorization, flash wording and card styles.
- Follow `app/views/public/enquiries/new.html.erb` for the searchable country
  select (`Country.options`, the `searchable-select` controller).
- Use `form_with model: [ :admin, @organization ]` through `TechDriveFormBuilder`;
  the form starts with `form.error_summary`.
- Breadcrumbs on the overview and forms: "Clients" to the organisation name,
  then "Edit" on the edit page.
- The section key `"admin/client_organizations" => "Clients"` makes the sidebar
  item current on all three controllers.
- Keep the dashboard's "Client organisations" count on `ClientOrganization.active`.
- Never trust status from params beyond the model's agreement check. Archive and
  restore go only through the archives controller.
- Do not add search, pagination, `dependent:` deletes or new audit events.
- If the column-lambda table API proves awkward in ERB, keep the same locals
  contract and markup, and record the adjustment in the spec as a mechanical
  correction.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":22862,"specSha256":"37d288f232b54099b1d9f0f8e6e330ba4ddf7c9e0ba77d0135ee7762bf347637","branch":"refs/heads/feature/client-organisation-records-and-admin-screens","head":"4681caf344170d7b610a4ad5f20442ffff18d672","baseRef":"refs/heads/main","baseCommit":"5a9fd6b8a5b703b67999c199057cf971577f511e","sourceTree":"db47491f925cccf6b236680c76e807ea1a2128e1","landing":"local-merge","absentOptional":[]} -->

## Findings

### 17a/F-36 [P2] closed - A refused new-client form swaps "Based on country" for a fixed currency

**File:** app/models/client_organization.rb:24 (also app/models/client_organization.rb:29, app/views/admin/client_organizations/_form.html.erb:17, spec/requests/admin/client_organizations_spec.rb:165)
**Found:** 2026-12-07 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** `default_currency_from_country` runs `before_validation` on create, so it writes the derived currency into the in-memory record even when the save is then refused. The 422 form re-renders from that record, and the currency select no longer shows the user's answer, "Based on country". It shows the currency worked out from the country they had picked at that point. The spec says the 422 form keeps answers and that a new organisation's currency can be left to its country (A-03). A scratch request probe, run outside the repo and then deleted, showed both effects. First, posting a blank name with country NZ and "Based on country" answered 422 with NZD selected. Resubmitting that form with the name filled in and the country changed to AU stored `default_currency: "NZD"` for an Australian client, against A-03. Second, with the country left blank the summary lists "Default currency is not included in the list", although the user did not answer the currency question. The existing 422 example checks other fields but not the currency. This is P2, not P1: the path needs a server-side refusal (mostly a blank name, since the browser blocks the other invalid inputs) followed by a change of country, the wrong value is visible in the form and on the overview, and it can be edited before any billing feature reads it.
**Suggested fix:** Keep the user's blank answer on a refused create. For example, in the `create` failure branch, reset `@organization.default_currency = nil` when the submitted value was blank. Or move the A-03 default to `before_create` and skip the currency inclusion check for a new record with a blank currency. Extend the 422 request example to expect "Based on country" still selected. Add an example that a blank country does not also report a currency error. No current requirement is lost.
**Resolution:** Repaired 2026-12-07 by /implement (17a step 6); awaiting re-review. The A-03 default moved from `before_validation` to `before_create` (`app/models/client_organization.rb:24-25`), so it runs only once the record is valid, and the currency check skips a new organisation whose currency is blank (`app/models/client_organization.rb:30`). New model examples: a refused create keeps the currency blank, a blank country reports only the country error, and an existing organisation still needs a currency. The 422 request example now expects no currency selected, with "Based on country" first. Against the reviewed model, three of these checks fail: the two model examples and the 422 example, which runs once as admin and once as staff, so four failures. With the repair, `bin/ci` passed (922 examples, 0 failures). Re-reviewed 2026-12-07 by /audit independent (target 4681caf): closed. `default_currency_from_country` now runs `before_create` (`app/models/client_organization.rb:25`), after validation, and the currency check skips only a new record with a blank currency (`app/models/client_organization.rb:30`), so an existing organisation still needs NZD or USD. A refused create keeps the blank answer, so the 422 form shows "Based on country" with no option selected (`spec/requests/admin/client_organizations_spec.rb:176-179`). A resubmission with another country gets that country's A-03 default. A blank country reports only the country error (`spec/models/client_organization_spec.rb:22-42`). A scratch probe, run in a rolled-back test transaction outside the repo and then deleted, confirmed two cases. A valid Australian create with a blank currency stores USD. A whitespace-only name is refused without filling in a currency. The repair introduced no new defect.

## Independent review

**Status:** passed
**Target commit:** 4681caf344170d7b610a4ad5f20442ffff18d672
**Base commit:** 5a9fd6b8a5b703b67999c199057cf971577f511e
**Base ref:** main
**Spec hash:** 37d288f232b54099b1d9f0f8e6e330ba4ddf7c9e0ba77d0135ee7762bf347637
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-07T08:13:57Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-07T08:24:30Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `git status --porcelain=v1 --untracked-files=all`, `shasum -a 256 blueprint/context/current-feature.md`: pass (HEAD, merge base and spec hash match the request; only the two evidence files differ; spec is tracked, so no snapshot)
- `bin/rubocop`: pass (261 files, no offenses)
- `bin/brakeman --no-pager -q --exit-on-warn --exit-on-error`: pass (0 warnings, 0 errors)
- `bin/bundler-audit check`: pass (no vulnerabilities, against the local advisory database)
- `bundle exec rspec`: pass (922 examples, 0 failures, system specs with axe included)
- Scratch model probe in a rolled-back test transaction (outside the repo, deleted): pass
- Scratch query-count request probe (outside the repo, deleted): pass (list 4 queries and Contacts tab 7 queries, unchanged from one row to four)
- `bin/importmap audit`: unavailable (needs the network; not approved for this review)
- `bin/ci`: unavailable (not run as a whole, because its setup step runs development `db:prepare` and clears log and tmp, and its importmap step needs the network; its other steps ran individually above)

## Evidence

- Reviewed the complete `5a9fd6b..4681caf` delta (39 files): the migration and schema, `ClientOrganization`, `OrganizationMembership`, `Admin::ClientOrganizationPolicy`, the three controllers, `ClientOrganizationsHelper`, the seven views, `components/_table` and `components/_tabs`, the admin layout, routes, the docs, the factory and all eleven spec files.
- Authorization: every controller authorizes the class with the right query before any lookup and loads records only through `policy_scope`, so refused staff get 403 and unknown ids get 404. The request specs and the route walk cover this.
- Mass assignment: create does not permit `status`, `archived_at` is never permitted, and `status_matches_archived_at` refuses any form change into or out of `archived`. The probe confirmed that a blank status is a validation error, not a database error.
- Escaping: all stored text renders through ERB escaping, and notes keep line breaks through CSS. The archive confirmation, which holds the organisation name, is written with `textContent` (`app/javascript/controllers/confirm_controller.js:28`).
- Performance: the list counts contacts in one subquery and the Contacts tab preloads users. Query counts stay the same as rows grow (probe).
- Migration: reversible by construction (bulk `change_table`, an up-only backfill, a named check constraint and `add_reference`). The model spec checks that the constraint rejects a mismatched status or date.
- F-36 repair re-examined in `app/models/client_organization.rb`, `app/views/admin/client_organizations/_form.html.erb` and the specs: defect gone, no new defect.

## Findings

- F-36 [P2] closed: a refused new-client form keeps "Based on country"; the repair holds
- F-37 [P3] open: no query-count regression spec for the client list and the Contacts tab
- F-19 to F-35 not re-examined: their files are outside this delta, and their status is unchanged

## Remaining risk

- `bin/importmap audit` did not run (network), so JavaScript pin advisories were not checked.
- `bin/ci` did not run as a whole. Its setup step (development `db:prepare`, log and tmp clearing) was skipped. The test database preparation and the CSS build were not rerun: RSpec used the maintained test schema and the existing `app/assets/builds/tailwind.css`.
- `bin/bundler-audit check` used the local advisory database, last updated 2026-12-03, without refreshing it.
- The migration's rollback and re-migrate were not rerun by the reviewer, because the development database was off limits. Reversibility was checked by reading the migration against `db/schema.rb`.
- `archive!` and `restore!` use `update!`, so a row saved before 17a that breaks the new name-length or country-list rules would answer 500 on Archive or Restore. Before 17a, only the seeds created organisations, and the seeded one is valid. This was not checked against any deployed data.
- Check was not required. Browser evidence comes only from the system spec inside the RSpec run.

## Try it now

Run or do:

Run `bin/rails db:migrate` and `bin/dev`. Sign in at http://localhost:3000/login as admin@example.test with `development-only-password`, then enter the code from the newest file in `tmp/mails/`. Click Clients, open Example Client Ltd, click Archive and confirm, then open Clients and the Archived tab.

Expected:

The Current list shows Example Client Ltd with New Zealand, NZD, Active and 1 contact. Its overview has Profile and Contacts tabs, and Contacts lists Casey Client as Owner. The confirmation reads "Archive Example Client Ltd? It moves to the archived list. Its contacts can still sign in to the portal." After Confirm, the notice "Archived Example Client Ltd." appears with a Restore button, and the client is listed only under Archived.

This proves:

An administrator can browse the client list, open an organisation's Profile and Contacts tabs, and archive it through the confirmation.
