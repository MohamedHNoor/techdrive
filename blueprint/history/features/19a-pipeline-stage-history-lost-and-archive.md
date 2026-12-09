# Feature: Pipeline, stage history, lost and archive

**From build-plan:** feature 19a
**Build attempt:** 1
**Status:** verified
**Branch:** feature/pipeline-stage-history-lost-and-archive

## Goal

Administrators, and staff with `can_manage_leads`, move leads through the seven
pipeline stages (PRD §6.1). They can do this on a Kanban board at
`/admin/leads/pipeline`, by dragging a card or with the stage select on each
card, or from the lead's own page. Every stage change goes on the lead's
activity timeline, with who made it and when. Moving a lead to Lost asks for a
reason. Any lead can be archived, which takes it off the board and out of the
lead list, and restored again from an Archived tab.

This is the first half of feature 19 (P3-06). Assignment, staff access to
assigned leads and notifications follow in 19b.

Owner decisions (2026-12-10):
- Columns list their leads newest first. There is no manual ordering, so the
  planned `position` column is not added.
- The lost reason is one required line of free text, at most 300 characters.
- Any lead, at any stage, can be archived.

## In scope

**Data**
- Migration `add_pipeline_fields_to_leads`, the 19a part of the planned
  `extend_leads_for_crm`:
  - `leads.lost_reason` (string, null)
  - `leads.archived_at` (datetime, null)
  - check constraint `leads_lost_reason_check`:
    `(stage = 'lost') = (lost_reason IS NOT NULL)`
- No `position` column and no `(stage, position)` index (owner decision).

**Model: `Lead`**
- Scopes `current` (`archived_at IS NULL`) and `archived`
  (`archived_at IS NOT NULL`), and `archived?`.
- `LOST_REASON_LENGTH = 300`.
- `lost_reason` is normalized: NUL characters removed, then stripped, and
  blank becomes nil.
- Validations:
  - when the stage is lost, `lost_reason` is required and at most 300
    characters
  - otherwise `lost_reason` must be absent, matching the check constraint
- `change_stage(to, by:, lost_reason: nil)` moves the lead and writes the
  timeline entry, under a row lock (Data / contracts).
- `archive!(by:)` and `restore!(by:)` do the same for archiving.

**Stage changes**
- `PATCH /admin/leads/:lead_id/stage` (`Admin::Leads::StagesController#update`).
  It takes `lead[stage]` and an optional `return_to`. Outcomes:
  - A value outside `Lead::STAGES` changes nothing. It redirects back with
    the alert "Choose a stage from the list."
  - An archived lead changes nothing. It redirects back with the alert
    "Restore this lead before changing its stage."
  - Lost, from another stage, changes nothing yet. It redirects to the Mark
    as lost page, keeping `return_to`.
  - The lead's current stage changes nothing and writes no timeline entry.
    It redirects back with the notice "<name> is already in <Stage>."
  - Any other stage is applied. It redirects back with the notice
    "Moved <name> to <Stage>."
- "Back" is the pipeline when `return_to` is exactly `pipeline`. Otherwise it
  is the lead's page. No other value is honoured, so this cannot be used as an
  open redirect.
- Back on the pipeline, the moved card's name link is scrolled into view and
  focused. This uses `flash[:scroll_to] = dom_id(lead, :card)` and the
  existing `scroll-into-view` controller, so keyboard users keep their place.

**Mark as lost**
- `GET /admin/leads/:lead_id/loss/new` and `POST /admin/leads/:lead_id/loss`
  (`Admin::Leads::LossesController`). They take `lead[lost_reason]` and pass
  `return_to` through.
- The page has:
  - breadcrumbs: Leads › <name> › Mark as lost
  - the heading "Mark <name> as lost"
  - a required text field "Why was this lead lost?", `maxlength` 300, with the
    hint "Only TechDrive staff can see this. For example, chose another
    agency."
  - a "Mark as lost" button, and a "Cancel" link back to where the user came
    from
- A blank or too-long reason re-renders the page with status 422, the error
  summary (focused, as the form builder already does) and the field error.
- On success, the lead is Lost, the reason is stored and the timeline entry
  is written. It redirects back with the notice "Marked <name> as lost."
- A lead that is already Lost, or archived, gets the same redirects and
  messages as a stage change, on both `new` and `create`.

**Archive and restore**
- `POST` (archive) and `DELETE` (restore) on `/admin/leads/:lead_id/archive`
  (`Admin::Leads::ArchivesController`). This follows
  `Admin::ClientOrganizations::ArchivesController`.
- Both redirect to the lead's page, with "Archived <name>." or
  "Restored <name>.". Repeating either changes nothing and writes no entry.
- The Archive button asks for confirmation (`turbo_confirm`): "Archive <name>?
  The lead leaves the pipeline and the lead list. You can restore it from
  Archived leads."

**Lead page (`admin/leads/show`)**
- A current lead gets a stage form under the header: a select labelled
  "Stage" with the current stage selected, and a "Change stage" button. An
  archived lead has no stage form.
- A Lost lead shows "Lost reason: <reason>" in the header line.
- An archived lead shows an "Archived" badge, "Archived <date>" and a Restore
  button. A current lead shows an Archive button.
- These controls render only when `policy([ :admin, Lead ]).update?`.
- Timeline entries get titles and icons per kind (Data / contracts). The
  empty state's message becomes "Notes and stage changes appear here, newest
  first."

**Pipeline**
- `GET /admin/leads/pipeline` (`Admin::Leads::PipelinesController#show`), with
  the heading "Pipeline" and the view tabs.
- Seven columns, in `Lead::STAGES` order. Each column is a labelled section
  with the stage name and its count, and lists that stage's current leads
  newest first. All the leads come from one query.
- Each card shows:
  - the lead's name, linking to its page
  - the company, when there is one
  - the service label
  - the received date
  - a stage form: a select, a "Move" button whose accessible name includes
    the lead's name, and a hidden `return_to=pipeline`
- An empty column shows "No leads in this stage." and still accepts drops.
- With no current leads at all, the page shows the empty state "No leads in
  the pipeline" with the message "New enquiries from the contact form start in
  New. Archived leads are under Archived."
- Columns have a fixed width, and the board scrolls sideways on narrow
  screens. The page itself stays at the window's width.

**Drag and drop: the `kanban` Stimulus controller**
- Dropping a card on another column sets the card's select to that column's
  stage and submits the card's form. That takes the same path as the select,
  including the Mark as lost page for the Lost column. Dropping a card on its
  own column does nothing.
- The column under a dragged card is highlighted. There is no animation.
- Without JavaScript, by keyboard, or on touch screens (where HTML5 drag and
  drop doesn't run), the select and the Move button do the same job. This is
  the WCAG 2.5.7 single-pointer alternative.

**Lead list views**
- The lead list shows current leads only. Its subtitle becomes "Every current
  lead, whatever its source, newest first." With no current leads and no
  filters, its empty state reads "No current leads" with the message
  "Enquiries sent through the website's contact form become leads here.
  Archived leads are under Archived."
- `/admin/leads?status=archived` lists archived leads with the same filters
  and pagination. It has the heading "Archived leads", the table caption
  "Archived leads" and its own empty states: "No archived leads", or "No
  archived leads match these filters".
- `status` (only the value `archived`) is kept through the filter form,
  "Clear filters", pagination and the past-the-end redirect.
- The list, the archived list and the pipeline share view tabs
  (`components/tabs`, label "Lead views"): "List", "Pipeline" and "Archived".

**Authorization**
- `Admin::LeadPolicy#update?` admits administrators and staff with
  `can_manage_leads`. Assigned staff are added in 19b.
- The stage, loss and archive controllers call
  `authorize [ :admin, Lead ], :update?` in their first `before_action`, so
  refused users get 403 before any lookup. They load the lead through
  `policy_scope([ :admin, Lead ])`, so an unknown id is a 404.
- The pipeline calls `authorize [ :admin, Lead ]` (`index?`) and reads through
  `policy_scope`.

**Logging**
- Add `"lead.lost_reason"` to `filter_parameters`, as feature 18 did for the
  note text.

**Docs**
- `docs/authorization.md`: the lead rows and a Feature 19a paragraph.
- `docs/design-system.md`: the Kanban rows.
- `docs/database-schema.md`: the `leads` columns, checks and indexes, and the
  migration plan.

## Out of scope

- Assignment, `assigned_to_id`, the assignee filter, staff access to assigned
  leads, and notifications (19b).
- Ordering cards within a column, and the `position` column (owner decision).
- A fixed list of lost reasons (owner decision).
- Editing lead details, budget and currency; follow-ups (20); proposals (21+);
  conversion and any rule tied to Won (23).
- Search, filters or paging on the pipeline.
- Live updates when someone else moves a lead. The board shows changes on the
  next load.
- The Enquiries list (16a) is unchanged. It keeps every website enquiry,
  archived or not, as the consent record.
- Audit log events for stage changes or archiving. They are not in
  `docs/authorization.md` §7, and the timeline is the record.

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`.
Implement every step in order and run that step's checks. Then present one
review packet for the whole feature. Don't pause for approval between steps or
create checkpoint commits. `/complete` makes the single feature commit.

Gates (`qualityGates.regular`):
- Audit and check are manual.
- Independent review is `when-sensitive`. This feature adds a migration and
  new write actions behind authorization, so expect
  `/audit independent current` to be required before `/complete`.
- The try guide is `when-testable`.

## Build steps

- [x] **1. Pipeline fields and stage changes in the model.**
  - Generate and write the migration `add_pipeline_fields_to_leads` from Data /
    contracts.
  - In `Lead`, add:
    - the `current` and `archived` scopes and `archived?`
    - `LOST_REASON_LENGTH`, the `lost_reason` normalizer and validations
    - `change_stage`, `archive!` and `restore!`
  - Update the header comment.
  - Add a `:lost` trait to the lead factory, with a reason.
  - Done when:
    - `bin/rails db:migrate`, `bin/rails db:rollback` and `bin/rails db:migrate`
      run cleanly on development, and `db/schema.rb` shows both columns and
      the check.
    - The model specs pass, covering:
      - a move writes one `stage_change` entry with `from`, `to`, the actor
        and the time
      - moving to the current stage writes nothing
      - Lost needs a reason and stores it in the entry's body
      - leaving Lost clears the reason
      - an archived lead refuses a stage change, with the error
      - normalization: a NUL inside the reason, and an all-space reason
      - the 300-character limit
      - `archive!` and `restore!` write one `system` entry each and repeat as
        no-ops
      - the `current` and `archived` scopes
      - the check constraint refuses a Lost lead without a reason, and a
        reason on another stage, through `update_columns`
- [x] **2. Stage change and Mark as lost.**
  - Add `Admin::LeadPolicy#update?`.
  - Add the `stage` and `loss` routes, `Admin::Leads::StagesController`,
    `Admin::Leads::LossesController` and `admin/leads/losses/new.html.erb`.
  - Add the `return_to` handling and the log filter.
  - Done when the policy spec and new request specs pass, covering:
    - 403 for staff without the flag and for a client user, on every action
    - 404 for an unknown lead
    - each stage-change outcome above, with its message
    - `return_to=pipeline`, and a foreign `return_to` ignored
    - Lost redirects to the Mark as lost page
    - a blank, too-long, or NUL-containing reason
    - success with "Marked <name> as lost."
    - a lead that is already Lost, or archived, on `new` and `create`
    - a lead name containing `<script>` is escaped on the page
    - `lead[lost_reason]` is `[FILTERED]` in `request.filtered_parameters`
- [x] **3. Archive, restore and the lead page.**
  - Add the `archive` route and `Admin::Leads::ArchivesController`.
  - Add the lead page controls (stage form, lost reason, archived badge and
    date, Archive and Restore).
  - Add a helper that turns a `LeadActivity` into a timeline item, and use it
    in `show`.
  - Done when:
    - Request specs pass for archive and restore: messages, no-op repeats,
      403 and 404.
    - The lead page shows:
      - the stage form for a current lead, and none for an archived lead
      - the lost reason
      - the Archive or Restore button
      - no controls at all for a user without `update?`
    - The helper spec covers every title and icon in Data / contracts,
      including an unknown kind.
    - The existing timeline query-count example still passes.
- [x] **4. The pipeline board.**
  - Add the `pipeline` route, placed before `resources :leads` so
    `/admin/leads/pipeline` is never read as a lead id.
  - Add `Admin::Leads::PipelinesController`, `admin/leads/pipelines/show`,
    the components `components/_kanban_column` and `components/_kanban_card`,
    and the lead card partial `admin/leads/pipelines/_card`.
  - Each card's form uses `namespace: dom_id(lead)` so its field ids are
    unique.
  - Check whether the form builder's `select` can hide its label visually. If
    it can, use the label "Stage for <name>". If not, show a visible "Stage"
    label.
  - Done when request specs pass, covering:
    - the seven column headings with their counts
    - only current leads in the policy scope (archived ones are absent)
    - newest first within a column
    - the empty column text and the page empty state
    - `scroll-into-view` is on the moved card's link only after a move
    - 403 for staff without the flag
    - escaping
    - a query-count example: the same count with one lead and with five,
      following `spec/requests/admin/staff_members_spec.rb:66`
    - "Leads" stays current in the sidebar
- [x] **5. Lead list views and the Archived tab.**
  - Add `status` to `read_filters` and use the `current` or `archived` scope.
  - Add the view tabs to the list, the archived list and the pipeline, plus
    the archived headings, caption and empty states, and keep `status` in the
    form and links.
  - Done when request specs pass, covering:
    - the list hides archived leads
    - `?status=archived` shows only archived ones
    - filters and pagination combine with `status`
    - the past-the-end redirect keeps `status`
    - a `status` value other than `archived` is ignored
    - the tabs mark the current view with `aria-current="page"`
    - the existing lead list examples still pass
- [x] **6. Drag and drop.**
  - Add `app/javascript/controllers/kanban_controller.js` and its data
    attributes in the kanban components.
  - Done when `spec/system/lead_pipeline_spec.rb` passes:
    - Dragging a card to another column, with
      `drag_to(target, html5: true)`, moves it. The toast reads "Moved <name>
      to <Stage>." and the card is in the new column with its link focused.
    - Dropping a card on its own column sends no request.
    - Choosing a stage in a card's select and pressing Move does the same,
      with the keyboard.
- [x] **7. Lost, archive and docs in the browser journey.**
  - Extend the system spec. Drag a card onto Lost, which opens the Mark as
    lost page. Submit blank to see the error summary focused, then give a
    reason and return to the pipeline with the card in Lost. Open the lead,
    see the reason and the timeline entries, archive it (confirm dialog), see
    it on the Archived tab and not on the board, then restore it.
  - Run `expect_wcag_clean` on the pipeline, the Mark as lost page and the
    lead page.
  - Update the three docs.
  - Done when the system spec and `bundle exec rspec` pass, `bin/rubocop`
    reports no offenses and `bin/brakeman --no-pager` reports no warnings.
- [x] **8. Repair F-39: the lead list's empty state.**
  - With every lead archived, the lead list said "No leads yet". Change its
    no-filter empty state to the title "No current leads" and the message
    "Enquiries sent through the website's contact form become leads here.
    Archived leads are under Archived.", matching the pipeline.
  - Done when the request spec (no leads, and only archived leads) and the
    system journey assert the new text, and `bundle exec rspec`,
    `bin/rubocop` and `bin/brakeman --no-pager` pass.
- [x] **9. Repair F-40: the board's sideways scroll stays inside the board.**
  - The screen-reader-only text in the column counts and Move buttons is
    absolutely positioned with no positioned ancestor, so it escaped the
    board's `overflow-x-auto` and widened the whole page. Make each column
    in `components/_kanban_column` its own containing block (`relative`).
  - Done when a system example at 375x812 shows the page no wider than the
    window while the board itself scrolls sideways, and `bundle exec rspec`,
    `bin/rubocop` and `bin/brakeman --no-pager` pass.

## Files / areas

- `db/migrate/<timestamp>_add_pipeline_fields_to_leads.rb`, `db/schema.rb`
- `app/models/lead.rb`, `spec/factories/leads.rb`, `spec/models/lead_spec.rb`
- `app/policies/admin/lead_policy.rb`,
  `spec/policies/admin/lead_policy_spec.rb` (create it if absent)
- `config/routes.rb`, `config/initializers/filter_parameter_logging.rb`
- `app/controllers/admin/leads_controller.rb`
- `app/controllers/admin/leads/stages_controller.rb`,
  `losses_controller.rb`, `archives_controller.rb`, `pipelines_controller.rb`
- `app/views/admin/leads/index.html.erb`, `show.html.erb`
- `app/views/admin/leads/losses/new.html.erb`
- `app/views/admin/leads/pipelines/show.html.erb`, `_card.html.erb`
- `app/views/admin/leads/_view_tabs.html.erb`, shared by the list and the
  pipeline
- `app/views/components/_kanban_column.html.erb`, `_kanban_card.html.erb`
- `app/helpers/lead_activities_helper.rb` and its spec
- `app/javascript/controllers/kanban_controller.js`
- `spec/requests/admin/leads_spec.rb`, `spec/requests/admin/leads/stages_spec.rb`,
  `losses_spec.rb`, `archives_spec.rb`, `pipelines_spec.rb`
- `spec/system/lead_pipeline_spec.rb`
- `docs/authorization.md`, `docs/design-system.md`, `docs/database-schema.md`

## Data / contracts

**Migration `add_pipeline_fields_to_leads`**
```ruby
add_column :leads, :lost_reason, :string
add_column :leads, :archived_at, :datetime
add_check_constraint :leads, "(stage = 'lost') = (lost_reason IS NOT NULL)", name: "leads_lost_reason_check"
```
No code path can make a lead Lost before this feature, so the constraint needs
no backfill. If `db:migrate` fails on existing data, stop and report it rather
than inventing reasons.

**`Lead#change_stage(to, by:, lost_reason: nil)`**
- It runs in `with_lock`. Set attributes only after taking the lock, because
  `lock!` reloads the record.
- It returns true when the lead moved or was already in `to`, and false with
  `errors` otherwise (archived lead, invalid reason).
- On a move, in the same transaction, it:
  - sets `stage`
  - sets `lost_reason` to the given reason for Lost, and to nil otherwise
  - saves
  - creates
    `lead_activities(kind: "stage_change", actor: by, occurred_at: Time.current,
    metadata: { "from" => old, "to" => new }, body: <reason when Lost, else nil>)`
- An archived lead gets the base error "Restore this lead before changing its
  stage." and nothing changes.

**`archive!(by:)` and `restore!(by:)`**
- They run in `with_lock`, and do nothing when the lead is already in that
  state.
- They set or clear `archived_at` and create
  `lead_activities(kind: "system", actor: by, occurred_at: Time.current,
  metadata: { "event" => "archived" | "restored" })` in the same transaction.

**Timeline items** (helper, for `components/_timeline`)

| Entry | Icon | Title | Body |
|---|---|---|---|
| `note` | `chat` | Note | the note |
| `stage_change` | `arrow-right` | Moved from <From> to <To> | the lost reason, when moved to Lost |
| `system`, `archived` | `info` | Archived | none |
| `system`, `restored` | `info` | Restored | none |
| any other | `info` | `kind.humanize` | the body |

- The meta is the actor's name, or "System".
- Stage names are `stage.humanize`, as on the list ("Proposal sent").

**Routes, inside `namespace :admin`**
```ruby
namespace :leads do
  resource :pipeline, only: :show          # /admin/leads/pipeline, before resources :leads
end
resources :leads, only: %i[ index show ] do
  scope module: :leads do
    resources :activities, only: :create
    resource :stage, only: :update
    resource :loss, only: %i[ new create ]
    resource :archive, only: %i[ create destroy ]
  end
end
```
The helpers are `admin_leads_pipeline_path`, `admin_lead_stage_path(lead)`,
`new_admin_lead_loss_path(lead)`, `admin_lead_loss_path(lead)` and
`admin_lead_archive_path(lead)`.

**Params**
- `params.expect(lead: [ :stage ])` and `params.expect(lead: [ :lost_reason ])`.
- `return_to` is read only as `params[:return_to] == "pipeline"`.
- The list's `status` filter accepts only `"archived"`.

**Kanban DOM contract**
- The board element has `data-controller="kanban"`.
- Each column has `data-kanban-target="column"` and
  `data-kanban-stage="<stage>"`.
- Each card is a `draggable="true"` element with `data-kanban-target="card"`,
  containing exactly one stage form with one `select`.
- On drop, the controller sets that `select`'s value to the column's stage and
  calls `form.requestSubmit()`, so Turbo handles it like a click on Move.

**Rendering**
- Every lead value and lost reason is escaped ERB text. There is no
  `html_safe` and no `simple_format`.

## Testing

RSpec, as declared in `AGENTS.md`.
- Model: `spec/models/lead_spec.rb` (step 1).
- Policy: `update?` for an administrator, `staff_leads`, `staff_sam`, a
  deactivated staff user and a client user.
- Request specs per controller (steps 2 to 5), using the `world` helpers and
  `sign_in_as`.
- Helper: the timeline items.
- System: `spec/system/lead_pipeline_spec.rb` with drag (`html5: true`),
  keyboard, Lost, archive and restore, and `expect_wcag_clean` on three pages.
  Capybara 3.40 emulates HTML5 drag events for Selenium with Chrome when
  `html5: true` is passed.
- The final gate is `bundle exec rspec`, after `bin/rails tailwindcss:build`.
  The baseline on 2026-12-10 was 1120 examples, 0 failures.

## Notes for the AI

- Reuse what exists:
  - `Admin::ClientOrganizations::ArchivesController` and its header buttons,
    for archiving
  - the `scroll-into-view` controller and the flash `scroll_to` key from
    feature 18, for focus after a move
  - `components/tabs`, `components/empty_state`, `components/card` and
    `status_badge`
  - the `Lead::STAGES` order
- The sidebar already marks "Leads" current for any controller path under
  `admin/leads`. Check it on the pipeline and the Mark as lost page, and don't
  add a new section entry.
- The 422 for a bad reason must render the Mark as lost page, not redirect,
  so the error summary keeps focus (coding standards, Error handling).
- Keep `return_to` to the single literal `pipeline`. Never redirect to a URL
  taken from params.
- Don't add `position`, audit log events, pipeline filters, live board
  updates, or any 19b behaviour (assignment, notifications, staff scope).
- Don't change the Enquiries list.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":23715,"specSha256":"2b9f9b22becca9c88716a4aa06b44670b3a6e38fb343b7ab6225b5a9db74af96","branch":"refs/heads/feature/pipeline-stage-history-lost-and-archive","head":"69e3a98e212d36fd6d7e7d3415bc4c05133c5849","baseRef":"refs/heads/main","baseCommit":"184d2559b0985490fbfa1b586c6cdfb2b8cbd114","sourceTree":"bfa85e620107d31db887f7c9cd80c6d074bf36d3","landing":"local-merge","absentOptional":[]} -->

## Findings

### 19a/F-39 [P3] closed - The lead list says "No leads yet" when every lead is archived

**File:** app/views/admin/leads/index.html.erb:62 (also spec/system/lead_pipeline_spec.rb:99)
**Found:** 2026-12-10 by /audit independent (scope: current; lens: quality)
**Why it matters:** Feature 19a made the lead list show current leads only. Its subtitle now says "Every current lead", and the archived list and the pipeline got their own empty states. The pipeline's message even says "Archived leads are under Archived." The list's no-filter empty state was left as "No leads yet" with "Enquiries sent through the website's contact form become leads here." Once every lead is archived, that statement is false: leads exist, and the page tells the user they don't. The feature's own system spec reaches this state and asserts the text (`spec/system/lead_pipeline_spec.rb:99`, after archiving the only lead). The Archived tab right above the message limits the harm. Nothing is lost or exposed; this is misleading copy.
**Suggested fix:** Change the empty state to describe current leads and point to the Archived tab, for example the title "No current leads" and the message "Enquiries sent through the website's contact form become leads here. Archived leads are under Archived.", matching the pipeline. Then update the two assertions (`spec/requests/admin/leads_spec.rb:190` and `spec/system/lead_pipeline_spec.rb:99`). No current requirement is lost.
**Resolution:** Fixed in feature 19a step 8. The lead list's no-filter empty state (`app/views/admin/leads/index.html.erb:62`) now reads "No current leads" with the message "Enquiries sent through the website's contact form become leads here. Archived leads are under Archived.", matching the pipeline. Covered by the updated empty-state example and a new "every lead is archived" example in `spec/requests/admin/leads_spec.rb`, and by the journey in `spec/system/lead_pipeline_spec.rb`. Re-reviewed 2026-12-10 by /audit independent (target b0290d9): closed. `app/views/admin/leads/index.html.erb:62-63` now renders "No current leads" with "Enquiries sent through the website's contact form become leads here. Archived leads are under Archived." whenever the current list is empty and unfiltered, including when every lead is archived. The repair commit changed only that copy and its assertions (`spec/requests/admin/leads_spec.rb`, the updated empty-state example and the new "every lead is archived" example, and `spec/system/lead_pipeline_spec.rb:99`); the filtered and archived empty states are unchanged. The full suite passes (1261 examples, 0 failures), and the repair introduced no new defect.

### 19a/F-40 [P2] closed - The pipeline makes the whole admin page scroll sideways, not only the board

**File:** app/views/admin/leads/pipelines/show.html.erb:18 (also app/views/components/_kanban_column.html.erb:6, app/views/admin/leads/pipelines/_card.html.erb:24, spec/system/lead_pipeline_spec.rb:7)
**Found:** 2026-12-10 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** The spec asks for fixed-width columns and a board that "scrolls sideways on narrow screens". The board is an `overflow-x-auto` container, but the `sr-only` text in each column's count badge (" leads", `_kanban_column.html.erb:12`) and in each card's Move button (the lead's name, `_card.html.erb:24`) is absolutely positioned, and no element between those spans and the root is positioned. Their containing block is therefore the page, not the board, so they escape the board's overflow clipping and widen the document to the full width of the seven columns. A scratch headless Chrome probe (run outside the repo, then deleted) measured `document.documentElement.scrollWidth` at 2099px in a 500px-wide window and 2363px in a 1400px-wide window, with seven `sr-only` spans past the right edge, while the lead list and the lead page stay at the window width. So on a phone or an ordinary laptop the whole admin page (heading, tabs and layout) pans sideways into blank space as well as the board, and panning on the board can move the page instead. Every control still works, and nothing is lost or exposed. The system spec runs at 2300px "so every drop target is on screen", which is wide enough to hide this.
**Suggested fix:** Make each column the containing block: add `relative` to the `<section>` classes in `app/views/components/_kanban_column.html.erb` (adding it to the board `div` in `pipelines/show.html.erb` also works). In the same probe, either change brought the document width back to the window width. Add a narrow-width example following `spec/system/homepage_spec.rb:22-24`: resize the pipeline to 375x812 and expect `document.documentElement.scrollWidth <= window.innerWidth`, while the board's own `scrollWidth` is larger than its `clientWidth`. No current requirement is lost.
**Resolution:** Fixed in feature 19a step 9. The column `<section>` in `app/views/components/_kanban_column.html.erb` now has `relative`, so the `sr-only` text in the column counts and the cards' Move buttons is positioned inside its column and scrolls with the board. The new example "scrolls the board sideways on a narrow screen, not the whole page" in `spec/system/lead_pipeline_spec.rb` resizes to 375x812 and expects the document no wider than the window while the board's own `scrollWidth` exceeds its `clientWidth`; it fails without `relative` and passes with it. Re-reviewed 2026-12-10 by /audit independent (target 69e3a98): closed. `app/views/components/_kanban_column.html.erb:7` gives every column `<section>` the `relative` class, so the `sr-only` count text (line 13) and the cards' Move-button text (`app/views/admin/leads/pipelines/_card.html.erb:24`) are positioned inside a column that sits within the board's `overflow-x-auto` container (`app/views/admin/leads/pipelines/show.html.erb:18`). A scratch headless Chrome probe (outside the repo, then deleted) with three leads measured `document.documentElement.scrollWidth` equal to the window width at 1400px and 500px wide; removing `relative` from the sections on the same page brought back 2362px and 2098px. The lead page and the Mark as lost page also stayed at the window width. The repair commit changed only that class, its comment and the new example (`spec/system/lead_pipeline_spec.rb:59-70`), which passes. Headless Chrome clamps the requested 375px window to 500px, but the board is still far wider than that, so the example still fails without the fix. The repair introduced no new defect.

## Independent review

**Status:** passed
**Target commit:** 69e3a98e212d36fd6d7e7d3415bc4c05133c5849
**Base commit:** 184d2559b0985490fbfa1b586c6cdfb2b8cbd114
**Base ref:** main
**Spec hash:** 2b9f9b22becca9c88716a4aa06b44670b3a6e38fb343b7ab6225b5a9db74af96
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-09T21:11:40Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-09T21:26:30Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`: pass (equals Target commit)
- `git merge-base main HEAD`: pass (equals Base commit; `main` is the local default branch)
- `shasum -a 256 blueprint/context/current-feature.md`: pass (equals Spec hash; the spec is tracked and unchanged from the target, so no snapshot applies)
- `git status --short` and `git diff HEAD --stat`: pass (only `blueprint/context/review.md` and `blueprint/context/findings.md` differ)
- `bin/rubocop`: pass (294 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"`: pass (1201 examples, 0 failures)
- `bundle exec rspec spec/system`: pass (61 examples, 0 failures)
- `bundle exec rspec spec/system/lead_pipeline_spec.rb`: pass (5 examples, 0 failures)
- `bundle exec rspec` (the project's defined order): pass on the third run (1262 examples, 0 failures). The first two runs failed 59 and 58 browser examples, every one with `Selenium::WebDriver::Error::InvalidSessionIdError` after headless Chrome dropped its connection in the first or second browser example; all 1201 non-browser examples passed in both
- `bundle exec rspec --exclude-pattern "spec/system/lead_pipeline_spec.rb"`: pass (1257 examples, 0 failures)
- `bundle exec rspec --seed 101`: pass (1262 examples, 0 failures)
- `bundle exec rspec --seed 202`: fail (1 failure, `spec/system/enquiry_spec.rb:7` cannot see the header link "Start a project" after `spec/system/public_layout_spec.rb`'s phone examples leave the window at phone width; an order dependency outside this delta, and random order is disabled in `spec/spec_helper.rb`)
- Scratch headless Chrome probe (outside the repo, then deleted): pass (page width measurements in Evidence)
- `bin/bundler-audit`: not run (the delta changes no gems)
- `bin/importmap audit`: unavailable (needs network access; the delta changes no pins)

## Evidence

- Reviewed the complete `184d255..69e3a98` delta (38 files, 3 commits) against the spec, across all four lenses. The request and findings files were excluded from the code scope.
- Authorization: `StagesController`, `LossesController` and `ArchivesController` call `authorize [ :admin, Lead ], :update?` in their first `before_action` and then load through `policy_scope`, and `PipelinesController` authorizes `index?` first. `Admin::BaseController` requires staff and verifies authorization. `update?` admits only administrators and active staff with `can_manage_leads`. Request specs cover 403 for four staff roles and a client, including unknown ids, 404 for unknown leads, and sign-in redirects.
- Input trust: the stage controller takes only `params.expect(lead: [ :stage ])`, filtered through `presence_in(Lead::STAGES)`, and the loss controller takes only `lead[lost_reason]`. `return_to` is read only as the literal `"pipeline"`, so the redirect targets are fixed route helpers (no open redirect). The public enquiry form still permits only its eight fields, so `stage`, `lost_reason` and `archived_at` are not mass-assignable. `lead.lost_reason` is filtered from logs, and a spec asserts it.
- Output safety: every lead value and lost reason is escaped ERB text. No `html_safe` or `simple_format` was added. The Archive confirmation message reaches the dialog through `textContent` (`app/javascript/controllers/confirm_controller.js:28`). Escaping specs cover the pipeline, the Mark as lost page and the lost reason.
- Data integrity: the migration adds `lost_reason`, `archived_at` and the reversible `leads_lost_reason_check`. Model validations mirror the check, and specs prove the constraint through `update_columns`. `change_stage` and `archive!`/`restore!` set attributes only after `with_lock`, re-check archived and current state under the lock, and write the timeline entry in the same transaction.
- Behaviour against the spec: each stage-change outcome and message, Lost through the Mark as lost page with a 422 re-render, no-op repeats, archived refusals on `new` and `create`, the lead page controls behind `update?`, timeline titles and icons, list and archived views with `status` kept through the form, Clear filters, pagination and the past-the-end redirect, the view tabs, and the drag, keyboard, Lost, archive and restore journey. All are implemented and covered by model, helper, policy, request and system specs.
- Performance: the pipeline loads every current lead in one query and the cards read only lead columns. A request spec holds the query count constant from one lead to five. The lead page still loads the timeline with its actors in one query.
- F-40 re-review: in a scratch headless Chrome probe, the document width equalled the window width at 1400px and 500px. Removing `relative` from the columns in the same page brought back 2362px and 2098px. The lead page and the Mark as lost page also stayed at the window width. Closed in the ledger.
- Browser crash diagnosis: the two failed full runs crashed headless Chrome in the first or second browser example (`spec/system/app_layout_spec.rb`), long before `lead_pipeline_spec` ran in the defined order. The same suite then passed in full (defined order, seed 101, and without `lead_pipeline_spec`), and `tmp/capybara` holds earlier clusters of zero-byte failure screenshots from 2026-12-07 and 2026-12-09, before this feature's browser spec existed.

## Findings

- F-40 [P2] closed: re-reviewed against the target; the repair holds and introduced no new defect
- No new findings in this pass

## Remaining risk

- Headless Chrome crashed at the start of the browser phase in two of three defined-order full runs in this reviewer environment. Clean runs and earlier crash clusters point to an environmental flake, but the cause was not isolated.
- The suite is not order-independent. Under `--seed 202`, `spec/system/enquiry_spec.rb:7` fails after `spec/system/public_layout_spec.rb`'s phone examples. This is outside this delta, and random order is disabled. The new `lead_pipeline_spec.rb` also leaves the window at 2300x1200 or phone width for later browser specs, following the existing pattern.
- The pipeline has no bound: every current lead, including all Won and Lost leads until someone archives them, renders as a card with its own form on one page. Paging is out of scope by owner decision, and the load has not been measured at a large lead count.
- `bin/importmap audit` is unavailable (network). `bin/bundler-audit` was not run because the delta changes no dependencies.
- The migration's `db:rollback` and re-migrate on development were not rerun in review. `add_check_constraint` with an expression is reversible, and the test schema matches `db/schema.rb`.
- HTML5 drag and drop was exercised only in headless Chrome through Capybara's emulation. It was not tried in Firefox or Safari, or with a real pointer.

## Try it now

Run or do:

1. Run `bin/dev`. Sign in at http://localhost:3000/login as an administrator; the verification code is at http://localhost:3000/letter_opener.
2. Click **Leads** in the sidebar, then the **Pipeline** tab.
3. Drag any card from **New** onto **Contacted**. With the keyboard, choose Contacted in that card's **Stage** select and press **Move** instead.

Expected:

A "Moved <name> to Contacted." toast. The board reloads with the card under **Contacted**, its name focused, and both column counts updated. Click the name: the first entry in the lead's **Activity** timeline reads "Moved from New to Contacted", your name and the time.

This proves:

Moving a card on the board changes the lead's stage and records who moved it, and when, on the lead's timeline.

If the board says "No leads in the pipeline", send one through http://localhost:3000/contact first.
