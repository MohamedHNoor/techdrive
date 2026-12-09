# Feature: Lead management

**From build-plan:** feature 18
**Build attempt:** 1
**Status:** verified
**Branch:** feature/lead-management

## Goal

Administrators, and staff with `can_manage_leads`, get a Leads area in the
admin dashboard. It lists every lead, whatever its source, newest first. They
can search it, filter it and page through it. Each lead has a detail page
showing the contact and enquiry fields and an activity timeline. Staff add
internal notes to that timeline. Pagination uses Pagy (ADR-020). The feature
adds the pagination and timeline components from `docs/design-system.md` §7.

## In scope

- Add the `pagy` gem and mark ADR-020 Accepted (see Open questions).
- Add `components/_pagination`: Previous and Next links plus "Page N of M",
  styled with daisyUI `join` and `btn`. Filters carry over between pages.
- Add `components/_timeline`: a labelled ordered list of entries, styled with
  daisyUI `timeline`.
- `/admin/leads` lists all leads newest first, 25 per page. Columns: name,
  stage, source, company, service and received time. It also shows a results
  summary ("Showing 1–25 of 57 leads").
- Search matches name, email or company, case-insensitive, as a substring.
- Filters: stage, source, and received date from and to. Dates are inclusive
  and use Pacific/Auckland days. The filters combine with each other and with
  search.
- Empty states: "No leads yet" when nothing exists, and "No leads match these
  filters" (with a Clear filters action) when filters remove everything.
- `/admin/leads/:id` is the lead detail page:
  - The heading shows the stage badge, the source and the received time.
  - A Contact card shows email (as a mailto link), company and country.
  - An Enquiry card shows service, timeline and project description.
  - Website leads link to their existing enquiry record, which holds the
    consent and source details.
  - An Activity section holds the note form and the timeline.
- A `lead_activities` table and `LeadActivity` model, per
  `docs/database-schema.md`. Feature 18 creates only `note` activities.
- Add a note: `POST /admin/leads/:lead_id/activities`. The server sets the
  kind, actor and time. On success, redirect to the Activity section with
  "Note added." On failure, re-render with the error.
- `Admin::LeadActivityPolicy#create?`: administrators and staff with
  `can_manage_leads`.
- A "Leads" sidebar entry (icon `funnel`), shown to anyone who passes
  `Admin::LeadPolicy#index?`.
- Badge colours for the lead stages that have none yet: `qualified`,
  `proposal_sent` and `negotiation` join "In progress" (`badge-info`).
- Update the docs: ADR-020, design-system §7 and §8 rows, authorization §3.1
  and the policy list.

## Out of scope

- **Assignment, and the assignee filter.** Assignment arrives in feature 19,
  so `assigned_to_id` doesn't exist yet; feature 19 adds the column and the
  filter. Until then, the "assigned to them" part of the lead rules in
  `docs/authorization.md` §3.1 doesn't apply.
- The other CRM columns on `leads`: `budget_cents`, `currency`, `position`,
  `lost_reason`, `archived_at`, `converted_*`, `client_organization_id`. Each
  is added by the feature that uses it.
- Creating or editing leads, stage changes, Kanban, lost and archive (19).
- Logging calls, emails or meetings. Only notes can be created.
- Editing or deleting notes. Notes are immutable history in this feature.
- Follow-ups (20), proposals (21+), conversion (23) and notifications (19).
- Any change to `/admin/enquiries`, which stays as built in 16a.
- Paginating the timeline, sortable columns, saved filters and export.
- Development seed data.

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`.
Implement every step in order, run that step's checks, then present one review
packet for the whole feature. Don't pause for approval between steps or create
checkpoint commits. `/complete` makes the single feature commit.

Gates (`qualityGates.regular`):
- Audit and check are manual.
- Independent review is `when-sensitive`. This feature adds a migration, a new
  authorization policy and screens over personal data (lead contact details),
  so expect `/audit independent current` to be required before `/complete`.
- The try guide is `when-testable`.

## Build steps

- [x] **1. Pagy and ADR-020.**
  - Add `pagy` to the Gemfile with a pessimistic constraint on its current
    major version, then run `bundle install`.
  - Before writing code against it, check the installed version's API with
    Context7. This feature uses:
    - `Pagy::Method`
    - `pagy(:offset, scope, limit:, page:, raise_range_error: true)`
    - `Pagy::RangeError#pagy`
    - the readers `page`, `last`, `previous`, `next`, `from`, `to`, `count`
    - `page_url(:previous)` and `page_url(:next)`
  - In `docs/decisions.md`, change ADR-020 to "Accepted". Add one line saying
    it was confirmed with feature 18, plus the paging contract from Data /
    contracts.
  - Done when `bundle exec ruby -e 'require "pagy"; puts Pagy::VERSION'`
    prints the version, `bin/bundler-audit` passes and `bin/rails runner 1`
    boots.
- [x] **2. Lead scopes and stage badges.**
  - In `Lead`, add:
    - `newest_first`: `created_at` descending, then `id`.
    - `search(term)`: `ILIKE` over `contact_name`, `email` and
      `company_name`, with the term passed through `sanitize_sql_like` and
      bound as a value, never interpolated.
    - `received_from(date)` and `received_until(date)`:
      `date.in_time_zone.beginning_of_day` and `.end_of_day`, inclusive.
  - Add `qualified`, `proposal_sent` and `negotiation` to the `badge-info`
    group in `StatusBadgeHelper` and to the design-system §8 table.
  - Done when `spec/models/lead_spec.rb` covers each scope, including `%` and
    `_` in a term matching literally and the date edges at 00:00 and 23:59:59
    Auckland time. Also a helper or request assertion that every value in
    `Lead::STAGES` renders a badge. `bundle exec rspec spec/models/lead_spec.rb`
    passes.
- [x] **3. Lead detail page (read-only).**
  - Add `resources :leads, only: %i[ index show ]` to the admin namespace.
  - Add `Admin::LeadsController`. Its first `before_action` is
    `authorize [ :admin, Lead ]`, so refusals are 403 before any lookup.
  - `show` loads through `policy_scope([ :admin, Lead ]).find`, so an unknown
    id is a 404.
  - Add `admin/leads/show`:
    - breadcrumbs Leads › name, and an `h1` with the name
    - a stage badge, the source label and a received `<time>`
    - a Contact card: Email as a mailto link, Company or "Not given", Country
    - an Enquiry card: Service or "Not given", Timeline label or "Not given",
      and Project description, escaped, in `whitespace-pre-line`
    - for `source_website?` leads only, a link "View enquiry and consent
      record" to `admin_enquiry_path`
  - `index` renders a plain placeholder list until step 4, so the route
    exists.
  - Done when `spec/requests/admin/leads_spec.rb` covers:
    - fields for a website lead and a referral lead (no enquiry link, "Not
      given" values)
    - HTML in the description rendered escaped
    - a 404 for an unknown id
    - a 403 for `staff_alex`, `staff_sam`, `staff_finance` and
      `staff_content`
    - the existing admin refusal for clients and guests (mirror
      `spec/requests/admin/enquiries_spec.rb`)
- [x] **4. Lead list: search, filters, pagination and sidebar.**
  - Read the filters only from `params.permit(:q, :stage, :source, :from, :to)`,
    so array or hash values are dropped, never a 500.
    - `q`: strip it, keep the first 100 characters, and ignore it when blank.
    - `stage` and `source`: used only when they are in `Lead::STAGES` or
      `Lead::SOURCES`; otherwise ignored.
    - `from` and `to`: `Date.iso8601`, with `Date::Error` treated as blank.
  - Page: `params[:page]` matching `/\A[1-9]\d{0,5}\z/`, otherwise 1.
  - Call `pagy(:offset, scope, limit: 25, page:, raise_range_error: true)`.
    Rescue `Pagy::RangeError` with a redirect to
    `admin_leads_path(active filters, page: error.pagy.last)`.
  - `components/_pagination`:
    - locals `(pagy:, label: "Pagination")`, and nothing is rendered when
      `pagy.last == 1`
    - a `<nav aria-label>` holding a daisyUI `join`
    - Previous: a `rel="prev"` link to `page_url(:previous)`, or a disabled
      `aria-disabled="true"` span on page 1
    - the text "Page N of M"
    - Next: mirrors Previous
  - `admin/leads/index`:
    - `h1` "Leads"
    - a GET filter form with labelled controls: Search (hint "Name, email or
      company"), Stage ("Any stage" plus each stage humanized), Source ("Any
      source" plus each source humanized), Received from and Received to
      (`date`)
    - an "Apply filters" button, plus a "Clear filters" link when any filter is
      active; the controls keep their submitted values
    - the results summary
    - `components/_table` with caption "Leads" and columns: Name (primary,
      linking to the lead), Stage (badge), Source, Company or "Not given",
      Service or "Not given", Received (`<time>`, long format)
    - the pagination component and both empty states
  - Sidebar: add `[ "Leads", admin_leads_path, "funnel" ]` after Enquiries,
    gated on `policy([ :admin, Lead ]).index?`. Add `"admin/leads" => "Leads"`
    to the sections map.
  - Done when `spec/requests/admin/leads_spec.rb` covers:
    - all sources listed, newest first
    - columns and summary text
    - each of search, stage, source, from and to, and a combination
    - `%` in the search matching literally
    - invalid stage, source and date values ignored
    - 26 leads → 25 on page 1, 1 on page 2, and Next and Previous links that
      carry the filters
    - `page=999` → redirect to the last page with the filters
    - `page=0`, `page=abc` and `page[]=1` → page 1 with status 200
    - both empty states
    - the sidebar entry present and current for admin and `staff_leads`, and
      absent for `staff_sam`
- [x] **5. Lead activities: table, model and policy.**
  - Add the `create_lead_activities` migration:
    - a uuid id
    - `lead_id` uuid, not null, with a foreign key to `leads` and no separate
      single-column index
    - `actor_id` uuid, nullable, with a foreign key to `users` and an index
    - `kind` string, not null, with check constraint
      `lead_activities_kind_check` over the nine kinds
    - `body` text
    - `metadata` jsonb, not null, default `{}`
    - `occurred_at` timestamptz, not null
    - timestamps
    - an index on `(lead_id, occurred_at)`
  - `LeadActivity`:
    - `KINDS`, and `enum :kind`, prefixed and validated
    - `belongs_to :lead`, and `belongs_to :actor, class_name: "User",
      optional: true`
    - `normalizes :body` (strip, blank → nil)
    - when the kind is `note`: body required, at most 5,000 characters
    - `occurred_at` required
    - `newest_first`: `occurred_at` descending, then `created_at` descending
  - `Lead has_many :lead_activities`.
  - Add a `lead_activity` factory (a note by `staff_leads`).
  - Add `Admin::LeadActivityPolicy`: `create?` is
    `user.staff_can?(:manage_leads)`; everything else is denied by the
    `ApplicationPolicy` default. It has no scope.
  - Done when `bin/rails db:migrate` updates `db/schema.rb`, and
    `bin/rails db:test:prepare` and both
    `spec/models/lead_activity_spec.rb` and
    `spec/policies/admin/lead_activity_policy_spec.rb` pass. The specs cover:
    - validations, enum values and ordering
    - the check constraint refusing an unknown kind through `update_column`
    - the policy admitting admin and `staff_leads`, and refusing every other
      world user, including a deactivated `staff_leads`
- [x] **6. Timeline and notes on the lead detail page.**
  - `components/_timeline`:
    - locals `(label:, items:)`, where each item is `{ icon:, title:, meta:,
      time:, body: }`, all plain text and escaped
    - `time` is a `Time` rendered as `<time datetime>` in long format
    - `body` is optional and rendered with `whitespace-pre-line`
    - an `<ol aria-label>` with daisyUI timeline markup; check the installed
      daisyUI timeline classes with Context7
  - On `admin/leads/show`, add an `h2#activity` "Activity" section:
    - When `policy([ :admin, LeadActivity ]).create?`, show a note form:
      - textarea label "Note", hint "Only TechDrive staff can see notes."
      - submit "Add note"
      - the TechDriveFormBuilder error summary and field errors
    - Then the timeline of
      `@lead.lead_activities.includes(:actor).newest_first`. Each item:
      - title: the kind humanized
      - meta: the actor's name, or "System" when there is no actor
      - time: `occurred_at`
      - body: the note text
    - With no activities, show the empty state "No activity yet" with
      `heading_tag: :h3`.
  - Routes: inside `resources :leads`, add `scope module: :leads do resources
    :activities, only: :create end`, giving `Admin::Leads::ActivitiesController`.
  - `Admin::Leads::ActivitiesController#create`:
    - Its first `before_action` is `authorize [ :admin, LeadActivity ]`, then
      the lead is loaded through `policy_scope([ :admin, Lead ]).find(params[:lead_id])`.
    - It builds a note with `kind: "note"`, `actor: Current.user`,
      `occurred_at: Time.current`, and `body` only from
      `params.expect(lead_activity: [ :body ])`.
    - On success it redirects to `admin_lead_path(lead, anchor: "activity")`
      with the notice "Note added."
    - Otherwise it renders `admin/leads/show` with status 422.
  - The sidebar needs no new sections entry: `controller_path`
    `admin/leads/activities` already starts with `admin/leads`. Check that
    Leads stays current on the 422 render.
  - Done when `spec/requests/admin/leads/activities_spec.rb` covers:
    - admin and `staff_leads` add a note, which stores the kind, actor, lead,
      time and stripped body, then redirects and the flash shows
    - extra params `kind`, `actor_id`, `lead_id` and `occurred_at` ignored
    - blank and 5,001-character bodies → 422, the error shown, no row created
    - 403 for refused staff with no row created
    - 404 for an unknown lead
    - the guest redirect
  - The step 6 cases in `spec/requests/admin/leads_spec.rb` also cover:
    - timeline order, newest first
    - the actor name, and "System" for a nil actor
    - HTML in a note rendered escaped, with line breaks kept
    - the empty state
    - no note form for a viewer without `create?` permission
- [x] **7. Journey spec and docs.**
  - `spec/system/lead_management_spec.rb`, signed in as `staff_leads`:
    1. Open Leads from the sidebar.
    2. Search, then filter by stage.
    3. Go to page 2 and back.
    4. Open a lead.
    5. Submit an empty note and see the error, with focus on the error
       summary.
    6. Add a note and see it at the top of the timeline.
    - `expect_wcag_clean` on the list with results, the filtered-empty list,
      and the detail page with a timeline.
  - Docs:
    - `docs/authorization.md`: §3.1 lead rows name `Admin::LeadPolicy` and
      `Admin::LeadActivityPolicy` (feature 18), and note that assignment
      arrives in 19; add both to the policy list.
    - `docs/design-system.md` §7: the Pagination row becomes
      `components/_pagination` (`pagy:`, `label:`), and the Timeline row
      becomes `components/_timeline` (`label:`, `items:`), both "P3 (18)".
    - Update the comments in `Lead` and `Admin::LeadPolicy` that point
      at "feature 18 onward".
  - Done when the system spec passes after `bin/rails tailwindcss:build`. Then
    the final gate passes: `bundle exec rspec`, `bin/rubocop`,
    `bin/brakeman --no-pager` and `bin/bundler-audit`.
- [x] **8. Repair review findings F-39 and F-40.** The independent review of
  checkpoint `59fb52c` passed but recorded these two.
  - **F-39 (P2), crafted filter values raise a 500:**
    - `from` and `to` are parsed only when they match `\A\d{4}-\d{2}-\d{2}\z`.
      This bounds the length and the year to the contract's `YYYY-MM-DD`.
      Anything else is ignored, and an impossible date such as `2026-13-45`
      still falls to `Date::Error`.
    - NUL characters are removed from `q` before it is stripped and truncated.
    - Add `{ from: "300000-01-01" }`, `{ to: "-5000-01-01" }`,
      `{ from: "1" * 200 }`, `{ from: "20261207" }` and `{ q: "\u0000" }` to the
      "ignores filter values" example. Add an example that `q: "Pri\u0000ya"`
      searches for "Priya", and that the edge years `0001-01-01` and
      `9999-12-31` answer 200.
  - **F-40 (P3), no spec guards the timeline's actor preload:**
    - Add `Lead#activity_timeline` (`lead_activities.includes(:actor).newest_first`).
      Use it in both `Admin::LeadsController#show` and the 422 render in
      `Admin::Leads::ActivitiesController`, so one preload serves both paths.
    - Add a query-count example to `spec/requests/admin/leads_spec.rb`,
      following `spec/requests/admin/staff_members_spec.rb:66`. The detail
      page runs the same number of queries with one note as with several
      notes by different actors, including one with no actor.
    - Add a model example that `Lead#activity_timeline` preloads actors.
  - Mark both findings `fixed` in `blueprint/context/findings.md`, never
    `closed`.
  - Done when the new examples fail without the fix, and `bundle exec rspec`,
    `bin/rubocop`, `bin/brakeman --no-pager` and `bin/bundler-audit` pass. The
    review gate then needs a new approved checkpoint and a fresh independent
    review.
- [x] **9. Repair review findings F-41 and F-42.** The independent review of
  checkpoint `c37c052` passed, closed F-39 and F-40, and recorded these two.
  - **F-41 (P3), a NUL inside a note's text raises a 500:**
    - `LeadActivity` `normalizes :body` removes NUL characters before
      stripping, so every writer of activities gets it.
    - A model example: `"Called\u0000 back."` becomes "Called back.", and a
      body of only NULs and spaces becomes nil, so it fails validation.
    - A request example: posting `"Called\u0000 back."` redirects and stores
      "Called back.". Posting only `"\u0000"` answers 422 with the blank
      error.
  - **F-42 (P3), lead search and note text logged unfiltered:**
    - Add `/\Aq\z/` and `"lead_activity.body"` to
      `config/initializers/filter_parameter_logging.rb`. Extend its comment to
      name the lead search and notes. The exact `q` match keeps parameters
      that merely contain "q" in the log.
    - Request examples: on the lead list, `q` is `[FILTERED]` in
      `request.filtered_parameters` and in `request.filtered_path`, which
      builds the "Started GET" line, while `stage` stays visible. On a note,
      `lead_activity[body]` is `[FILTERED]`.
  - Mark both findings `fixed` in `blueprint/context/findings.md`, never
    `closed`.
  - Done when the new examples fail without the fix, and `bundle exec rspec`,
    `bin/rubocop`, `bin/brakeman --no-pager` and `bin/bundler-audit` pass. The
    review gate then needs a new approved checkpoint and a fresh independent
    review.
- [x] **10. Repair review finding F-43.** The independent review of
  checkpoint `92485ce` passed, closed F-41 and F-42, and recorded this one.
  - **F-43 (P3): after a note is added, the page stays at the top.** Turbo
    follows the redirect through `fetch`, which drops `#activity`, so the
    browser stays at the top. The user chose the scroll option, not turning
    Turbo off for the form.
    - On success, `Admin::Leads::ActivitiesController#create` keeps the
      `#activity` redirect and adds `flash[:scroll_to] = "activity"`. The
      flash partial renders only `notice` and `alert`, so the key never shows
      as a toast.
    - Add `app/javascript/controllers/scroll_into_view_controller.js`. On
      connect it waits one animation frame, so Turbo's own scroll to the top
      runs first. Then it calls `scrollIntoView({ block: "start" })` and
      `focus({ preventScroll: true })`, as `smooth_scroll_controller.js` does.
    - On `admin/leads/show`, the Activity heading gets `tabindex="-1"`. It gets
      `data-controller="scroll-into-view"` only when `flash[:scroll_to]` is
      `"activity"`, so a normal visit or a reload stays at the top.
    - Request examples:
      - after a note is added, the followed redirect has the controller on
        `h2#activity`
      - a plain visit to the lead page doesn't
    - A system example in a short window (1400×600): after adding a note,
      `#activity` has focus and its top is inside the viewport.
  - Mark the finding `fixed` in `blueprint/context/findings.md`, never
    `closed`.
  - Done when the new examples fail without the fix, and `bundle exec rspec`
    (after `bin/rails tailwindcss:build`), `bin/rubocop`,
    `bin/brakeman --no-pager` and `bin/bundler-audit` pass. The review gate
    then needs a new approved checkpoint and a fresh independent review.

## Files / areas

- `Gemfile`, `Gemfile.lock` (pagy)
- `db/migrate/<timestamp>_create_lead_activities.rb`, `db/schema.rb`
- `app/models/lead.rb`, `app/models/lead_activity.rb`
- `app/policies/admin/lead_policy.rb` (comment only),
  `app/policies/admin/lead_activity_policy.rb`
- `app/controllers/admin/leads_controller.rb`,
  `app/controllers/admin/leads/activities_controller.rb`
- `app/views/admin/leads/index.html.erb`, `app/views/admin/leads/show.html.erb`
- `app/views/components/_pagination.html.erb`,
  `app/views/components/_timeline.html.erb`
- `app/helpers/status_badge_helper.rb`
- `app/views/layouts/admin.html.erb` (sidebar entry and sections map)
- `config/routes.rb` (admin namespace)
- `spec/factories/lead_activities.rb`, `spec/models/lead_spec.rb`,
  `spec/models/lead_activity_spec.rb`,
  `spec/policies/admin/lead_activity_policy_spec.rb`,
  `spec/requests/admin/leads_spec.rb`,
  `spec/requests/admin/leads/activities_spec.rb`,
  `spec/system/lead_management_spec.rb`
- `docs/decisions.md`, `docs/design-system.md`, `docs/authorization.md`

## Data / contracts

**`lead_activities`** (matches `docs/database-schema.md`):

| Column | Type | Rules |
|---|---|---|
| id | uuid | `gen_random_uuid()` |
| lead_id | uuid, not null | FK → leads |
| actor_id | uuid | FK → users; null means system |
| kind | string, not null | check: `note`, `call`, `email`, `meeting`, `stage_change`, `assignment`, `proposal`, `conversion`, `system` |
| body | text | required, at most 5,000 characters, when the kind is `note` (model) |
| metadata | jsonb, not null | default `{}`; unused by notes |
| occurred_at | timestamptz, not null | the server's time at creation |
| created_at, updated_at | timestamptz | |

The table has an index on `(lead_id, occurred_at)` and one on `actor_id`.
Leads and users are never deleted (leads are archived in 19, users are
deactivated), so both foreign keys keep the default restrict behaviour.

**Routes** (admin namespace):
- `GET /admin/leads` → `admin/leads#index`
- `GET /admin/leads/:id` → `admin/leads#show`
- `POST /admin/leads/:lead_id/activities` → `admin/leads/activities#create`
  - the only accepted param is `lead_activity[body]`
  - a missing `lead_activity` key → 400, the existing `params.expect`
    behaviour

**List query params** (all optional; invalid values are ignored rather than
errors):

| Param | Accepted value | Effect |
|---|---|---|
| `q` | text, trimmed, first 100 characters | name, email or company contains it, case-insensitive, as a literal |
| `stage` | one of `Lead::STAGES` | equals |
| `source` | one of `Lead::SOURCES` | equals |
| `from`, `to` | `YYYY-MM-DD` | received on or after `from` 00:00, and on or before `to` 23:59:59.999999, in Pacific/Auckland |
| `page` | 1–999999 | 25 leads per page, newest first; past the last page → 302 to the last page with the same filters |

**Authorization:**
- List and detail use `Admin::LeadPolicy#index?` and `#show?`, unchanged:
  administrators and staff with `can_manage_leads`.
- Adding a note uses `Admin::LeadActivityPolicy#create?`, with the same rule.
- Staff without the permission get 403 before any lookup.
- Leads load only through `policy_scope([ :admin, Lead ])`.
- The actor always comes from `Current.user`.
- Notes are internal and never reach the client portal.

**Audit:** adding a note writes no `AuditLog` row. The `lead_activities` row
is the record: it holds the actor and the time, and it can't be changed in this
feature.

**Rendering:** every lead field and note body is rendered as escaped text.
Multi-line text keeps its line breaks through `whitespace-pre-line`, never
`simple_format` or `html_safe`.

## Testing

Use the commands in `AGENTS.md`. No Verify command is declared, so the final
gate is `bundle exec rspec` (after `bin/rails db:test:prepare` and
`bin/rails tailwindcss:build`), `bin/rubocop`, `bin/brakeman --no-pager` and
`bin/bundler-audit`.

- **Model:**
  - `Lead` scopes: search escaping, date edges in Auckland time, and
    ordering.
  - `LeadActivity`: validations, enum, ordering and the database check.
- **Policy:** `Admin::LeadActivityPolicy` against every `world` user. Keep the
  existing `Admin::LeadPolicy` spec passing unchanged.
- **Request:**
  - `admin/leads`: list, search, filters, invalid input, pagination and
    redirects, empty states, detail fields, timeline, escaping, sidebar, 403,
    404 and the guest redirect.
  - `admin/leads/activities`: create, validation, ignored params, 403, 404 and
    the guest redirect.
- **System:** the full journey for `staff_leads`, with axe checks on three
  states.

Use `travel_to` for every time-dependent assertion; offsets are +13:00 in
December. Use `let!` for world records counted inside `expect { }` blocks,
which is the 17b lesson.

## Notes for the AI

- Follow the 17a and 17b patterns:
  - the 403-first `before_action { authorize ... }`
  - lookups through `policy_scope`
  - the `components/_table` column hashes
  - `status_badge`
  - the empty-state locals
  - TechDriveFormBuilder fields and the error summary
- `Admin::BaseController` runs `verify_policy_scoped` on `index`, so the list
  must start from `policy_scope([ :admin, Lead ])`.
- Include `Pagy::Method` in `Admin::LeadsController` only; it is the one
  paginated list.
- Pass `page:` to `pagy` explicitly from the sanitised value. Don't let Pagy
  parse a raw param.
- Redirect for an out-of-range page only to `admin_leads_path(...)` built from
  the permitted filters, never from `request.url` or the referrer.
- `StatusBadgeHelper#status_badge_class` raises `KeyError` for an unmapped
  status. Keep it loud, and add the three stages.
- `lead.timeline_label` and `service_label` can be nil for non-website leads;
  render "Not given".
- The stage and source labels are `humanize`d values: "Proposal sent" and
  "Website".
- The sidebar highlight uses `controller_path.start_with?`. Check that
  `admin/leads` and `admin/leads/activities` mark Leads as current, and that
  `admin/enquiries` doesn't.
- Don't add an assignee filter, a column or any 19+ behaviour. If something in
  the plan seems to require it, stop and revise the spec.

## Open questions

1. **ADR-020 (Pagy).** The build plan says "Pagy (confirm ADR-020)".
   Approving this spec confirms Pagy, and step 1 marks ADR-020 Accepted. If
   you'd rather not add the gem, say so: step 1 becomes limit and offset
   pagination written in the app, with the same `_pagination` contract.
2. **Assignee filter.** The plan lists "assignee" among the list filters.
   This spec defers it, with `assigned_to_id`, to feature 19, where leads
   first get assigned. Say so if you want the column and an
   "Assignee / Unassigned" filter added now instead.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":27727,"specSha256":"f605d5381910a404c4b65b4dfd7e5a3489a0c15158eade2a3acef2262eccce02","branch":"refs/heads/feature/lead-management","head":"da1d9770f1e0aaa37f1f4c52a38f9400d7ed04dc","baseRef":"refs/heads/main","baseCommit":"ae79f4e2660a4361d64ceea4bbccc6a153873ec7","sourceTree":"4eaf360ed644e197aa6edc180f4a2e60dac29a2f","landing":"local-merge","absentOptional":[]} -->

## Findings

### 18/F-39 [P2] closed - Crafted date or search values on the lead list raise a 500 instead of being ignored

**File:** app/controllers/admin/leads_controller.rb:51 (also app/controllers/admin/leads_controller.rb:35)
**Found:** 2026-12-09 by /audit independent (scope: current; lens: security)
**Why it matters:** The spec's list contract says `from` and `to` accept `YYYY-MM-DD` and that "invalid values are ignored rather than errors". Step 4 also promises "never a 500". `iso_date` rescues only `Date::Error`, and `Date.iso8601` accepts years of any length and sign. A scratch request probe (outside the repo, then deleted), signed in as `staff_leads`, found four crafted values that get through. `from=300000-01-01` and `to=-5000-01-01` parse, and then Postgres refuses the bound timestamp with `PG::DatetimeFieldOverflow`, because it only covers 4713 BC to 294276 AD. A `from` of 200 characters makes `Date.iso8601` raise a plain `ArgumentError` ("string length (200) exceeds the limit 128"), which `rescue Date::Error` does not catch. `q=a%00b` keeps its inner NUL byte through `strip`, and the pg driver raises `ArgumentError: string contains null byte`. Test mode uses `show_exceptions = :rescuable` and all four still raised, so production answers 500. Only administrators and `staff_leads` reach the list. The values need a hand-built URL, since browser date inputs stop at year 275760, and nothing is stored. So this is a broken contract on an internal screen, not a security break.
**Suggested fix:** In `iso_date`, return nil unless `value.match?(/\A\d{4}-\d{2}-\d{2}\z/)`, and only then parse. That is the contract's `YYYY-MM-DD`, and it bounds both the length and the year. In `read_filters`, treat a `q` that contains `"\0"` as blank, or remove NUL characters before `strip`. Add `{ from: "300000-01-01" }`, `{ to: "-5000-01-01" }`, `{ from: "1" * 200 }` and `{ q: "a\u0000b" }` to the "ignores filter values that don't fit" example at `spec/requests/admin/leads_spec.rb:98`. No current requirement is lost. Compact and week-date forms such as `20261207` or `2026-W49-1` stop being accepted, but the contract never offered them.
**Resolution:** Fixed 2026-12-09 in spec step 8 by /implement. `Admin::LeadsController#iso_date` now parses `from` and `to` only when they match `DATE_FORMAT` (`\A\d{4}-\d{2}-\d{2}\z`), so long, signed or extra-digit years are ignored before `Date.iso8601`. `read_filters` removes NUL characters from `q` before stripping. The "ignores filter values" example in `spec/requests/admin/leads_spec.rb` now covers `300000-01-01`, `-5000-01-01`, a 200-character date, `20261207` and a lone NUL. A new example shows `Pri\u0000ya` finds "Priya" and the edge years `0001-01-01` and `9999-12-31` answer 200. These examples failed before the fix. Awaiting /audit re-review. Re-reviewed 2026-12-09 by /audit independent (target c37c052): closed. `iso_date` (`app/controllers/admin/leads_controller.rb:55-59`) parses only values that match `DATE_FORMAT`, and `read_filters` (line 37) removes NUL before stripping. All four original crafted values are in the example at `spec/requests/admin/leads_spec.rb:98`, and the full suite passes. A scratch request probe (outside the repo, then deleted), signed in as `staff_leads`, also got 200 with the value ignored or applied correctly for `0000-01-01` as both `from` and `to`, `9999-12-31` as `from`, a trailing newline, full-width digits, `2026-02-29`, backslashes, a control character and NULs only. Invalid UTF-8 gets Rails' own 400. The repair added no new defect. The same NUL problem on the note form is a separate finding, F-41.

### 18/F-40 [P3] closed - No spec fails when the lead timeline's actor preload is removed

**File:** spec/requests/admin/leads_spec.rb:250 (also app/controllers/admin/leads_controller.rb:26, app/controllers/admin/leads/activities_controller.rb:16)
**Found:** 2026-12-09 by /audit independent (scope: current; lens: tests, performance)
**Why it matters:** `blueprint/context/coding-standards.md` (Database) says a collection spec should fail when the preload is removed, for example by counting queries. `spec/requests/admin/staff_members_spec.rb:66` already does this for the Team list. The lead page builds its timeline in two places, `show` and the 422 render of a failed note. Both use `@lead.lead_activities.includes(:actor).newest_first`, and the view reads `activity.actor&.name` for every entry. Both are correct today. A scratch request probe (outside the repo, then deleted) counted 7 queries for one entry and 7 for four entries by different actors, one of them nil. But the timeline examples assert only the rendered text, so dropping `includes(:actor)` from either place would pass the suite. The timeline is unpaginated, gains an entry with every note, and later features add more kinds to it.
**Suggested fix:** Add one example to `spec/requests/admin/leads_spec.rb` that follows `spec/requests/admin/staff_members_spec.rb:66`. Count the non-schema, non-cached queries for `GET admin_lead_path(lead)` with one note, add notes by other actors, and expect the same count. Building the timeline relation in one place (for example a `Lead#timeline` method used by both controllers) would let that one example guard both paths. No current requirement is lost.
**Resolution:** Fixed 2026-12-09 in spec step 8 by /implement. `Lead#activity_timeline` (`lead_activities.includes(:actor).newest_first`) now builds the timeline for both `Admin::LeadsController#show` and the 422 render in `Admin::Leads::ActivitiesController`, loaded once with `.load`. `spec/requests/admin/leads_spec.rb` adds a query-count example modelled on `staff_members_spec.rb:66`, with the baseline note by a user other than the signed-in one, so the query cache can't hide the preload. With the preload removed it fails, 6 queries becoming 8. `spec/models/lead_activity_spec.rb` checks that every actor is preloaded. Awaiting /audit re-review. Re-reviewed 2026-12-09 by /audit independent (target c37c052): closed. `Admin::LeadsController#show` (`app/controllers/admin/leads_controller.rb:27`) and the 422 render in `Admin::Leads::ActivitiesController` (`app/controllers/admin/leads/activities_controller.rb:16`) both use `Lead#activity_timeline`. A scratch request probe (outside the repo, then deleted) counted 6 queries with one entry and 6 with four (actors of different users and one nil) on both the show page and the 422 path. With `Lead#activity_timeline` stubbed to drop `includes(:actor)`, the repo's example's own steps went from 6 to 8 queries, so it fails, and the model example's `loaded?` check comes back false. The repair added no new defect.

### 18/F-41 [P3] closed - A NUL character inside a note's text raises a 500 instead of a save or a 422

**File:** app/models/lead_activity.rb:13 (also app/controllers/admin/leads/activities_controller.rb:13)
**Found:** 2026-12-09 by /audit independent (scope: current; lens: security, quality)
**Why it matters:** Step 6 says a note that can't be saved re-renders the lead page with status 422. `normalizes :body` only strips the ends, so a body with a NUL character inside it reaches the insert, and the pg driver raises `ArgumentError: string contains null byte`. A scratch request probe (outside the repo, then deleted), signed in as `staff_leads`, posted `lead_activity[body]` as `"a\u0000b"`. The request raised, and test mode uses `show_exceptions = :rescuable`, so production answers 500. A lone NUL is stripped and correctly answers 422. Nothing is stored, and only administrators and `staff_leads` can post a note, so the effect is an error page on an internal form. Step 8 already removes NUL from the list's search term for the same reason (F-39), so the feature's two text inputs now behave differently. The probe sent a hand-built request. Whether a browser paste can carry a NUL into the textarea was not tested.
**Suggested fix:** Remove NUL characters in the model's normalizer, `normalizes :body, with: ->(value) { value.delete("\0").strip.presence }`, so later writers of activities get it too. Add a request example that posts `"Called\u0000 back."` and expects the redirect and a stored "Called back.", and a model example for the normalizer. No current requirement is lost.
**Resolution:** Fixed 2026-12-09 in spec step 9 by /implement. `LeadActivity` `normalizes :body` now removes NUL characters before stripping (`value.delete("\0").strip.presence`), so every writer of activities gets it. `spec/models/lead_activity_spec.rb` shows `"Called\u0000 back."` becoming "Called back." and a body of only NULs and spaces becoming nil, which fails validation. `spec/requests/admin/leads/activities_spec.rb` shows the same note redirecting and storing "Called back.". These examples failed before the fix. Awaiting /audit re-review. Re-reviewed 2026-12-09 by /audit independent (target 92485ce): closed. `normalizes :body` (`app/models/lead_activity.rb:14`) removes NUL before stripping, and `Admin::Leads::ActivitiesController#create` (`app/controllers/admin/leads/activities_controller.rb:10-11`) still takes the body only through the model. A scratch request probe (outside the repo, then deleted), signed in as `staff_leads`, posted `"a\u0000b"`, a leading NUL, a trailing NUL, three NULs in a row and a NUL before a newline. Each one redirected and was stored without any NUL. NUL-and-whitespace-only bodies answered 422 with nothing stored. Other control characters that Postgres accepts (U+0007, U+001F) saved normally. A `call` entry and a `system` entry created directly through the model were cleaned the same way, so later writers are covered. The repair added no new defect. The full suite passes.

### 18/F-42 [P3] closed - The lead search term and the note text are written to the request log unfiltered

**File:** config/initializers/filter_parameter_logging.rb:11 (also app/controllers/admin/leads_controller.rb:37, app/controllers/admin/leads/activities_controller.rb:11)
**Found:** 2026-12-09 by /audit independent (scope: current; lens: security)
**Why it matters:** The log filter deliberately hides "an enquiry's sender and message (personal data, PRD §21)": `contact_name`, `description` and any name containing `email` are logged as `[FILTERED]`. This feature adds two parameters that carry the same data under other names. The list search `q` is usually a lead's name, email or company, as its hint says, and `lead_activity[body]` holds staff's notes about the person. Neither name matches the filter. The app's own `ActiveSupport::ParameterFilter`, run through `bin/rails runner` in test, left `q` set to an email address and the note body in plain text, while it filtered `contact_name`, `description` and `email`. Production logs at `info` to STDOUT (`config/environments/production.rb:59-62`), so the "Started GET /admin/leads?q=..." line and the Parameters line now carry lead emails, names and internal notes that the project chose to keep out of its logs. Only staff reach these screens and nothing new is stored, so this is a consistency gap, not a break.
**Suggested fix:** Add exact-match entries in the style of `/\Acode\z/`, for example `/\Aq\z/` and `"lead_activity.body"`, so names that merely contain "q" or "body" are still logged. Extend the comment to name the lead search and notes. No current requirement is lost.
**Resolution:** Fixed 2026-12-09 in spec step 9 by /implement. `config/initializers/filter_parameter_logging.rb` adds `/\Aq\z/` and `"lead_activity.body"`, with a comment naming the lead search and notes. A `ParameterFilter` check filtered `q` and `lead_activity[body]` but left `quote`, `stage`, `lead_activity[kind]` and `page[body]` alone. New request examples show `q` as `[FILTERED]` in both `request.filtered_parameters` and `request.filtered_path` (the "Started GET" line) while `stage` stays visible, and the note text as `[FILTERED]`. These examples failed before the fix. Awaiting /audit re-review. Re-reviewed 2026-12-09 by /audit independent (target 92485ce): closed. `config/initializers/filter_parameter_logging.rb:14-17` adds `/\Aq\z/` and `"lead_activity.body"`. The app's `ActiveSupport::ParameterFilter` filtered `q` and `lead_activity[body]` but left `quote`, `faq`, `stage`, `lead_activity[kind]` and `page[body]` alone. A scratch request probe (outside the repo, then deleted) also checked the two log lines the request examples do not cover. The page-past-the-end redirect's logged location read `/admin/leads?page=2&q=[FILTERED]` (Rails' `filtered_location`). The "Started GET" path for a Next link followed from a searched list read `q=[FILTERED]&page=2`. The repair added no new defect. Logging done outside Rails is a separate residual risk, listed in the review receipt, not part of this finding.

### 18/F-43 [P3] closed - Adding a note leaves the browser at the top of the lead page, not at the Activity section

**File:** app/controllers/admin/leads/activities_controller.rb:14 (also app/views/admin/leads/show.html.erb:61)
**Found:** 2026-12-09 by /audit independent (scope: current; lens: quality)
**Why it matters:** The spec's In scope says "On success, redirect to the Activity section with 'Note added.'" The controller sends `admin_lead_path(@lead, anchor: "activity")`, but the note form is a Turbo Drive form. Turbo follows the redirect through `fetch`, and a fetch response URL never carries a fragment, so `#activity` is dropped (turbo-rails 2.0.23). A scratch system probe (headless Chrome, outside the repo, then deleted) used a 1280x700 window and a lead with a long project description. After a note was added, the "Note added." toast showed, but `location.hash` was empty, `scrollY` was 0, and the Activity heading was 1499px down a 557px viewport. On a lead with a long description, staff see the toast but not the note they just added, which sits below the Contact and Enquiry cards. The journey spec passes regardless: it uses a 1400x1400 window and `within`, neither of which depends on scroll position. Nothing is lost or exposed. This is the app's only redirect with an anchor.
**Suggested fix:** This needs the owner's choice, because both options change behaviour. (a) Add `data: { turbo: false }` to the note form, so the browser follows the redirect natively and keeps `#activity`. Trade-off: a failed note's 422 page then sits at `/admin/leads/:id/activities`, which has no GET route, so reloading it answers 404. Also check that the error summary still takes focus on a full page load. (b) Keep Turbo and land on the section in the page. For example, the flash could carry the target, or a tiny Stimulus controller could scroll to `#activity` after a successful note. Either way, extend `spec/system/lead_management_spec.rb` to use a shorter window and assert that the URL hash is `#activity` or that the Activity heading is in view after "Add note". If landing at the top with the toast is acceptable, the owner can accept this finding instead, and the spec's "redirect to the Activity section" wording would then describe only the server's `Location`. No current requirement is lost under (a) or (b).
**Resolution:** Fixed 2026-12-09 in spec step 10 by /implement, with the scroll option the user chose. `Admin::Leads::ActivitiesController#create` keeps the `#activity` redirect and adds `flash[:scroll_to] = "activity"` (the flash partial renders only `notice` and `alert`). On `admin/leads/show`, the Activity heading has `tabindex="-1"` and, only for that flash, `data-controller="scroll-into-view"`. The new `scroll_into_view_controller.js` waits one animation frame, so Turbo's scroll to the top runs first, then scrolls the heading into view, focuses it without scrolling and removes its own `data-controller` so a cached copy doesn't scroll again. Request examples check the controller is on the followed redirect but not on a plain visit. A system example at 1400x600 shows `h2#activity` focused, its top in the upper half of the viewport and `scrollY` above 0. These examples failed before the fix. Awaiting /audit re-review. Re-reviewed 2026-12-09 by /audit independent (target da1d977): closed. `Admin::Leads::ActivitiesController#create` (`app/controllers/admin/leads/activities_controller.rb:16`) keeps the `#activity` redirect and sets `flash[:scroll_to]`, which `layouts/shared/_flash` never shows (it slices `notice` and `alert`). `app/views/admin/leads/show.html.erb:57-58` adds `data-controller="scroll-into-view"` only for that flash, and `app/javascript/controllers/scroll_into_view_controller.js` waits a frame, scrolls, focuses without scrolling and removes itself. A scratch probe (outside the repo, then deleted), signed in as `staff_leads` on a lead with a long description, found the following. At 1400x600 with the controller unloaded through `window.Stimulus.unload`, the page stayed at `scrollY` 0 with the heading 1079px down, so the defect returns without the repair and the repo's system example would fail. With the controller, the heading was focused and 176px from the top, and at 390x700 (phone width) it was focused and in view. A blank note straight after a success answered 422 with focus on the error summary and no controller on the heading. A later visit through the list stayed at the top with no controller. At request level, only the redirect's followed page carries the controller: neither a later 422 nor a later plain visit does. The repair added no new defect. The full suite passes.

## Independent review

**Status:** passed
**Target commit:** da1d9770f1e0aaa37f1f4c52a38f9400d7ed04dc
**Base commit:** ae79f4e2660a4361d64ceea4bbccc6a153873ec7
**Base ref:** main
**Spec hash:** f605d5381910a404c4b65b4dfd7e5a3489a0c15158eade2a3acef2262eccce02
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-08T23:29:49Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-08T23:36:35Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 --untracked-files=all`, `git diff --name-only <target>`, `git diff --cached --name-only`: pass (HEAD, merge base and spec hash match the request; the spec is tracked, so no snapshot applies; only `blueprint/context/review.md` and `blueprint/context/findings.md` differ from the target)
- `bundle exec rspec`: pass (1120 examples, 0 failures, including the headless Chrome system specs)
- `bin/rubocop`: pass (281 files inspected, no offenses detected)
- `bin/brakeman --no-pager`: pass (0 security warnings, 0 errors)
- `bin/bundler-audit`: pass (no vulnerabilities found, against the local advisory database)
- Scratch probe specs outside the repo (request and headless Chrome, then deleted): pass (F-43 scroll and focus at 1400x600 and 390x700; with the controller unloaded the page stays at the top; no scroll controller on a later 422 or a later visit; malformed lead ids answer 404 and malformed note params answer 400; a note pasted up to the textarea's `maxlength` with 50 line breaks is sent with LF line breaks under Turbo and saves within the 5,000-character limit)
- `bin/importmap audit`, `bin/ci`: unavailable (not run; see Remaining risk)

## Evidence

- Reviewed the full `ae79f4e..da1d977` delta (34 files, review and findings files excluded): both controllers, `Lead` scopes and `activity_timeline`, `LeadActivity`, `Admin::LeadActivityPolicy`, the migration and `db/schema.rb`, the list, detail, pagination and timeline views, the sidebar, routes, the parameter filter, `scroll_into_view_controller.js`, the Pagy gem and lockfile, the docs and every new or changed spec, against the spec, `docs/database-schema.md` and the coding standards.
- Authorization: both controllers call `authorize` in their first `before_action`, so refused staff and clients get 403 before any lookup. Leads load only through `policy_scope([ :admin, Lead ])`. The note's kind, actor, lead and time are set on the server, and the body comes only from `params.expect(lead_activity: [ :body ])`. `staff_can?` refuses deactivated users. All of this is covered by specs.
- Input handling: filters come from `params.permit`, and `q` has NUL removed, is stripped and is limited to 100 characters. `stage` and `source` must be in their lists, and dates must match `YYYY-MM-DD`. The page must match `PAGE_FORMAT`. The out-of-range redirect is built only from the sanitised filters. Pagy's `page_url` is relative (`compose_url` adds `base_url` only when `absolute`), so the Host header can't reach the links. Search binds a `sanitize_sql_like` pattern.
- Output: every lead field and note is escaped ERB, and line breaks use `whitespace-pre-line`. There is no `html_safe` or `simple_format`. `mail_to` always adds `mailto:`. The escaping specs pass.
- Performance: the timeline is preloaded once by `Lead#activity_timeline` on both the show and 422 paths, and a query-count spec guards it. The list rows read only columns. `leads.created_at` is indexed, and the migration adds `(lead_id, occurred_at)` and `actor_id` indexes.
- F-43 repair: the flash partial renders only `notice` and `alert`, so `scroll_to` never shows. The controller removes its `data-controller` before Turbo caches the page. The heading follows the existing focus-target pattern (`tabindex="-1"` with `focus:outline-none`, as on `main` and the public sections).
- Tests: no focused, skipped or pending examples in the delta. Time-dependent assertions use `travel_to` or `freeze_time`.

## Findings

- F-43 [P3] closed: adding a note now brings the Activity section into view and focus (re-reviewed against `da1d977`)
- No new findings
- F-39 to F-42 stay closed. F-19 to F-23, F-25, F-26, F-31 to F-33, F-35, F-37 and F-38 come from earlier work, are untouched by this delta and stay open.

## Remaining risk

- `bin/importmap audit` was not run, because it queries the npm registry and network-backed audits need explicit approval. The delta adds no pins, only a local Stimulus controller.
- `bin/ci` was not run as a whole. Its RuboCop, Brakeman, bundler-audit and RSpec steps were run on their own and passed. Its setup step and its importmap audit were not run.
- `bin/bundler-audit` checked the local advisory database without updating it, so advisories published since its last update are not covered.
- Check was not required and was not run. The F-43 scroll and focus were exercised only in headless Chrome (the system specs and scratch probes). Safari, Firefox and screen readers were not tried.
- The parameter filter covers Rails' own logs. Request logs outside Rails, such as Thruster (`Dockerfile` CMD) or a proxy in front of it, may still record the `q` query string. This was not verified.
- The activity timeline is unpaginated by the spec's choice and grows with each note. That is fine at current volume, but it is unprofiled.
- The dashboard activity file (`blueprint/.state/run.json`) was not written by this reviewer, because the review boundary allowed writes only to the findings and review files.

## Try it now

Run or do:

1. Run `bin/dev`. Sign in at http://localhost:3000/login as an administrator; the verification code is at http://localhost:3000/letter_opener.
2. Click **Leads** in the sidebar, then click any lead's name.
3. Type `Called back, wants a quote` in **Note** and click **Add note**.

Expected:

A "Note added." toast, and the page moves to the **Activity** section by itself. The timeline's first entry reads **Note**, your name, the current date and time, then "Called back, wants a quote". **Leads** stays highlighted in the sidebar.

This proves:

The lead list opens a lead's detail page, and a note is saved with you as its author, shown at the top of the timeline, with the page brought to it.

If the list says "No leads yet", send one through http://localhost:3000/contact first. Your development database already has the new table.
