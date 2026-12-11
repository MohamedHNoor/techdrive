# Feature: Follow-ups and reminders

**From build-plan:** feature 20
**Build attempt:** 1
**Status:** verified
**Branch:** feature/follow-ups-and-reminders

## Goal

Staff who work on a lead can schedule follow-ups on it. Each follow-up has a
due time, an optional note and the person who will do it. Staff see their own
open follow-ups on one page and mark them done. An hourly job emails each
follow-up's assignee once, when it falls due, but only if they can still open
the lead. This is P3-08 in `docs/project-plan.md`, and it delivers Phase 3
acceptance criterion 2: "Follow-up reminders reach the assigned user once."

## In scope

- The `follow_ups` table and the `FollowUp` model, from the locked
  `docs/database-schema.md` § follow_ups contract.
- A "Follow-ups" section on the lead page: open and done follow-ups, an add
  form, and Mark done.
- A single rule for who can be given a follow-up on a lead. The form, the
  validation and the reminder check all use it.
- A "My follow-ups" page at `/admin/follow-ups`, with a sidebar link.
- `CrmMailer.follow_up_reminder`, with HTML and text parts, recorded in
  `email_deliveries`.
- `FollowUpReminderJob`, scheduled hourly in production through
  `config/recurring.yml`.
- `datetime_field` support in `TechDriveFormBuilder`.
- Updates to `docs/authorization.md`, `docs/database-schema.md` and
  `docs/integrations.md`.

## Out of scope

- Editing, rescheduling, reopening or deleting a follow-up. To change one, mark
  it done and add a new one.
- Follow-up entries on the activity timeline. The follow-up row itself records
  who completed it and when. There is no new `LeadActivity` kind.
- In-app notifications for reminders. The notifications event list and its
  check constraint stay unchanged.
- Reminders before the due time, repeat reminders, and per-user reminder
  preferences (feature 31).
- "Follow-ups due" on the dashboard (feature 23), follow-up dates on the lead
  list or Kanban cards, and a team-wide follow-up view for managers.
- Per-user time zones. Due times are entered and shown in the app's time zone
  (`Pacific/Auckland`), like every other time in the app.
- The open P3 findings, F-19 to F-41. Do not fix them here. New code must not
  repeat F-41's pattern of running queries in a view.

## Build loop

The config sets `workflow.stepReview: "feature"` and
`workflow.checkpointCommits: "disabled"`. `/implement` builds the steps in
order and runs each step's checks. It then presents one review packet for the
whole feature. There are no checkpoint commits; `/complete` creates the single
feature commit after review. If a step exposes a gap in the contract, stop and
ask instead of guessing.

## Build steps

- [x] 1. **Follow-up records.**
  - Migration `create_follow_ups`. It has a UUID primary key, like every table.
    - Columns: `lead_id` (uuid, not null, FK), `assigned_to_id` (uuid, not
      null, FK to users), `due_at` (not null), `note` (string),
      `completed_at`, `completed_by_id` (uuid, FK to users),
      `reminder_sent_at`, and timestamps. Time columns use `t.datetime`, like
      the existing tables.
    - Foreign keys use the schema's default RESTRICT.
    - Indexes: `lead_id`, `completed_by_id`, and the contract's
      `(assigned_to_id, completed_at, due_at)`. Add no separate index on
      `assigned_to_id`, because the composite index covers it.
    - Check `follow_ups_completion_check`:
      `(completed_at IS NULL) = (completed_by_id IS NULL)`.
  - `FollowUp` model:
    - Associations: `belongs_to :lead`, `belongs_to :assigned_to`
      (`User`), and `belongs_to :completed_by` (`User`, optional).
    - `NOTE_LENGTH = 300`. `note` is normalized by removing NUL characters,
      stripping, then `presence`.
    - Validations:
      - `due_at` must be present, no earlier than the year 1 and before the
        year 10000, in the app's time zone. A crafted value must answer 422,
        not cause a database error.
      - `note` is at most 300 characters.
      - On create, a lead that is archived is refused with the base error
        "Restore this lead before changing its follow-ups."
      - On create, and whenever `assigned_to_id` changes, the assignee must be
        one of `lead.follow_up_assignees`. The error message is "must be
        someone who can open this lead".
    - Scopes: `pending` (`completed_at` is nil), `done`, `soonest_first`
      (`due_at`, then `id`) and `recently_done_first`. Do not name a scope
      `open`.
    - `done?`, and `overdue?(now = Time.current)`, which is pending with
      `due_at <= now`.
    - `complete(by:)` runs under a row lock and reloads first.
      - On an archived lead it adds the base error above and returns false.
      - On a follow-up that is already done it returns true and changes
        nothing.
      - Otherwise it sets `completed_at` and `completed_by` and returns true.
  - `Lead`:
    - Add `has_many :follow_ups`.
    - Add `follow_up_assignees`: the `User.assignable` people who are lead
      managers (admin role or `can_manage_leads`) or who are this lead's
      assignee. One query.
  - A `follow_up` factory whose default record is valid.
  - Done when: `bin/rails db:migrate`, then a rollback and migrate again, all
    succeed. `db/schema.rb` shows the table, the indexes, the three foreign
    keys and the check. `bundle exec rspec spec/models/follow_up_spec.rb spec/models/lead_spec.rb`
    passes, covering every validation, both scopes' order, `overdue?`, a
    `complete` that runs twice, the archived refusal, the database check, and
    `follow_up_assignees`, including a deactivated assignee and a non-manager
    who is not the lead's assignee.

- [x] 2. **Follow-ups on the lead page.**
  - Routes, inside the existing `scope module: :leads` block:
    `resources :follow_ups, path: "follow-ups", only: :create` with a nested
    `scope module: :follow_ups { resource :completion, only: :create }`. This
    gives:
    - `POST /admin/leads/:lead_id/follow-ups`
    - `POST /admin/leads/:lead_id/follow-ups/:follow_up_id/completion`
  - `Admin::FollowUpPolicy`:
    - `create?` and `complete?` admit `user.staff?`.
    - `choose_assignee?` admits `user.staff_can?(:manage_leads)`.
  - `Admin::Leads::FollowUpsController#create`:
    - Authorize `[:admin, FollowUp]` before any lookup, then find the lead
      through `policy_scope([:admin, Lead])`.
    - Permit `follow_up: [:due_at, :note, :assigned_to_id]`.
    - Use `assigned_to_id` only when `choose_assignee?` allows it. Otherwise
      the follow-up goes to `Current.user`.
    - Success redirects to the lead page at `#follow-ups` with
      `flash[:scroll_to] = "follow-ups"` and a notice such as "Follow-up added
      for 15 December 2026, 9:00 AM."
    - Failure renders `admin/leads/show` with status 422 and the error
      summary.
  - `Admin::Leads::FollowUps::CompletionsController#create`:
    - Authorize `:complete?` first. Find the lead through the scope, then the
      follow-up through `lead.follow_ups`, so another lead's follow-up id is a
      404.
    - Call `complete(by: Current.user)`, then redirect to the lead page at
      `#follow-ups`. The notice is "Follow-up marked done." The notice for a
      repeat is "This follow-up was already done." An archived lead gets its
      refusal as an alert.
  - Shared page setup: `admin/leads/show` is rendered by
    `LeadsController#show`, `Leads::ActivitiesController#create` (on 422) and
    the new create (on 422). Put its loading in one controller concern that
    all three use.
    - It sets `@activities` and the follow-ups: pending ones soonest first,
      then done ones most recent first, with the assignee and the completer
      preloaded.
    - It sets the assignee choices for `choose_assignee?`, from
      `lead.follow_up_assignees`.
    - It sets a fresh `@note` and `@follow_up` unless the caller already set
      them. The default assignee is the lead's assignee when they are one of
      the choices, otherwise `Current.user`.
    - The view runs no queries.
  - `TechDriveFormBuilder`: add `datetime_field` to the text-style fields, and
    confirm that `include_seconds: false` reaches Rails.
  - View: add a "Follow-ups" section between the Enquiry card and Activity.
    - Its `h2` has `id="follow-ups"` and `tabindex="-1"`. It uses the same
      `scroll-into-view` flash hook as Activity.
    - The form is shown when the lead is not archived:
      - The error summary.
      - "Due": a `datetime_field` with `include_seconds: false`, the hint
        "New Zealand time.", required, and `max` set to `9999-12-31T23:59`.
      - "Note": the hint "Optional. What to follow up on.", with `maxlength`
        300.
      - "Assigned to": a select shown only when `choose_assignee?`.
      - The button "Add follow-up".
    - An "Open follow-ups" list. Each item shows:
      - the due time as a `<time>` in the long format;
      - an "Overdue" badge as text, not colour alone, when it is overdue;
      - "For {assignee}";
      - the note;
      - a "Mark done" button, hidden on an archived lead, whose accessible
        name includes the note or the due time.
    - A "Done" list. Each item shows the due time, the note, and "Done by
      {name}" with the time.
    - When the lead has no follow-ups at all, the empty state reads "No
      follow-ups yet" (an `h3`).
  - Done when:
    - `spec/policies/admin/follow_up_policy_spec.rb` passes.
    - `spec/requests/admin/leads/follow_ups_spec.rb` passes. It covers:
      - non-staff get 403 before any lookup;
      - a lead outside the scope is a 404;
      - staff without `can_manage_leads` create on their own lead, and the
        follow-up is theirs even when `assigned_to_id` is posted;
      - a manager assigns to a valid choice;
      - a manager is refused with 422 for someone who cannot open the lead;
      - a blank, garbled or year-10000 due time gets 422 with the summary;
      - an archived lead is refused.
    - `spec/requests/admin/leads/follow_ups/completions_spec.rb` passes. It
      covers marking done, recording who did it, a repeat, another lead's
      follow-up id (404) and an archived lead.
    - The existing lead page and notes specs still pass.

- [x] 3. **My follow-ups page.**
  - Route: add `resources :follow_ups, path: "follow-ups", only: :index` in
    the admin namespace, served by `Admin::FollowUpsController#index`.
    - Pagy, 25 per page.
    - Use the `PAGE_FORMAT` and `Pagy::RangeError` handling from
      `Admin::NotificationsController`.
  - `Admin::FollowUpPolicy`:
    - `index?` admits `user.staff?`.
    - `Scope` returns the user's own follow-ups whose lead is in
      `Admin::LeadPolicy::Scope`, and none for anyone else.
    - The controller adds `pending`, current leads only (not archived), and
      `soonest_first`, and preloads the lead.
  - View: the heading is "My follow-ups". Each item shows:
    - the lead's contact name, linked to its page at `#follow-ups`, and the
      company;
    - the due time and the Overdue badge;
    - the note;
    - a "Mark done" button that posts the completion with
      `return_to=my_follow_ups`.

    The empty state reads "No open follow-ups", with the message "Follow-ups
    assigned to you appear here, soonest first."
  - The completion controller redirects to `admin_follow_ups_path` only when
    `return_to` is exactly `my_follow_ups`. Any other value goes to the lead
    page.
  - Sidebar: add a "Follow-ups" link (icon `check`) after Leads. Show it when
    `policy([:admin, FollowUp]).index?`. Add `"admin/follow_ups" =>
    "Follow-ups"` to the layout's sections map so the link is marked current.
  - Done when: `spec/requests/admin/follow_ups_spec.rb` passes. It covers:
    - only the signed-in user's pending follow-ups on current leads they can
      open, soonest first;
    - the Overdue badge;
    - the empty state;
    - a client gets 403;
    - a page past the end redirects to the last page.

    The completion spec covers `return_to`. The policy scope spec covers a
    staff member who has lost the lead.

- [x] 4. **Reminder email and hourly job.**
  - `CrmMailer < ApplicationMailer` includes `TracksDelivery`.
    - `self.deliver_follow_up_reminder(follow_up)` calls
      `deliver_tracked_later(:follow_up_reminder, to: follow_up.assigned_to.email_address, record: follow_up)`.
    - The action reads the follow-up from `delivery.record`. The subject is
      "Follow-up due: {contact name squished and truncated to 80}".
    - It has HTML and text parts. They show the contact name and company, the
      due time in the long format, and the note when there is one. They also
      link to `admin_lead_url(lead, anchor: "follow-ups")`.
    - The recipients are always staff, so the lead's name and the
      staff-written note may appear. All text is escaped.
  - `FollowUpReminderJob < ApplicationJob`, `queue_as :low`, with
    `perform(now: Time.current)`.
    - Candidates are follow-ups that are pending, have no `reminder_sent_at`,
      have `due_at <= now`, and whose lead is current.
    - Each candidate is handled in its own transaction:
      - Lock the row and re-check those conditions.
      - Check that the assignee is still one of
        `lead.follow_up_assignees`.
      - If so, claim it by setting `reminder_sent_at = now`.
      - After that transaction commits, call
        `CrmMailer.deliver_follow_up_reminder`.
    - A candidate that is skipped stays unclaimed, and the next run checks it
      again.
  - `config/recurring.yml` production entry `follow_up_reminders`: class
    `FollowUpReminderJob`, queue `low`, schedule `every hour`.
  - Add a `CrmMailer` preview in `spec/mailers/previews/`, following the
    existing previews.
  - Done when: `spec/jobs/follow_up_reminder_job_spec.rb` passes. It covers:
    - one email and one `email_deliveries` row for a due follow-up;
    - a second run sends nothing;
    - no email for a follow-up that is not yet due, already done, already
      reminded, on an archived lead, assigned to a deactivated user, or
      assigned to a non-manager who is no longer the lead's assignee;
    - a skipped follow-up is sent on a later run once access is restored.

    `spec/mailers/crm_mailer_spec.rb` also passes. It covers the recipient,
    the subject, both parts, the link, an escaped note and the delivery row
    marked sent.

- [x] 5. **Browser journey and docs.**
  - `spec/system/lead_follow_ups_spec.rb`:
    - Sam Staff opens a lead assigned to him and submits the empty form. He
      sees the error summary.
    - He adds a follow-up and sees it under Open follow-ups.
    - He follows the sidebar's Follow-ups link, marks the follow-up done there,
      and sees the empty state.
    - `expect_wcag_clean` runs on the lead page in its error state and on My
      follow-ups.
    - If Capybara can't type into the datetime-local input, set it with a
      `Time` value. Do not change the field type to suit the test.
  - Docs:
    - `docs/authorization.md`: in the follow-ups row and the notes below it,
      add the policy, the routes, who can be given a follow-up, and that
      reminders re-check access when the job runs.
    - `docs/database-schema.md`: add the completion check and a migration-order
      note that feature 20 added `create_follow_ups`.
    - `docs/integrations.md`: add the `CrmMailer` and `FollowUpReminderJob`
      details (queue `low`, the claim made before the email is enqueued).
  - Done when: the system spec passes. The full `bundle exec rspec`,
    `bin/rubocop` and `bin/brakeman --no-pager` all pass.

- [x] 6. **Repair F-42: refuse due times before the year 1.**
  - The independent review found that a crafted due time with a year before
    4713 BC, such as `-4714-01-01T00:00`, passed validation and made Postgres
    raise, so the request answered 500 instead of 422.
  - Bound `due_at` at both ends: no earlier than `Time.zone.local(1)` and
    before `Time.zone.local(10_000)`, with the same message, "must be a real
    date and time". Year 0001 still saves.
  - Give the "Due" field `min` set to `0001-01-01T00:00`, to match its `max`.
  - Mark F-42 `fixed` in `blueprint/context/findings.md`, never `closed`.
  - Done when: `spec/models/follow_up_spec.rb` refuses `-4714-01-01T00:00`,
    `-99999-01-01T00:00` and `0000-12-31T23:59` and accepts
    `0001-01-01T00:00`. `spec/requests/admin/leads/follow_ups_spec.rb`
    answers 422 with the error summary for `-4714-01-01T00:00`. The full
    `bundle exec rspec`, `bin/rubocop` and `bin/brakeman --no-pager` all pass.

- [x] 7. **Repair F-46 and F-47: infinite due times and the email log.**
  - F-46: the timestamp type casts the exact strings `infinity` and
    `-infinity` to an infinite Float, not nil. The comparison then fails and
    re-rendering the form crashes, so the request answers 500. Normalize
    `due_at` so any cast value that is not a time becomes nil and gives "Due
    can't be blank", like any other unparseable value.
  - F-47: add `"CrmMailer#follow_up_reminder" => "Follow-up reminder"` to
    `EmailDelivery::NAMES`. Reword the email log's subtitle and empty state so
    they cover the emails it now lists ("Emails about enquiries and
    follow-ups"), since only `EnquiryMailer` and `CrmMailer` are tracked.
  - Mark F-46 and F-47 `fixed` in `blueprint/context/findings.md`, never
    `closed`.
  - Done when: `spec/models/follow_up_spec.rb` treats `infinity` and
    `-infinity` as blank. `spec/requests/admin/leads/follow_ups_spec.rb`
    answers 422 with "Due can't be blank" for both.
    `spec/models/email_delivery_spec.rb` and
    `spec/requests/admin/email_deliveries_spec.rb` show "Follow-up reminder"
    and the new wording. The full `bundle exec rspec`, `bin/rubocop` and
    `bin/brakeman --no-pager` all pass.

## Files / areas

- `db/migrate/*_create_follow_ups.rb`, `db/schema.rb`
- `app/models/follow_up.rb`, `app/models/lead.rb`
- `app/policies/admin/follow_up_policy.rb`
- `app/controllers/admin/follow_ups_controller.rb`,
  `app/controllers/admin/leads/follow_ups_controller.rb`,
  `app/controllers/admin/leads/follow_ups/completions_controller.rb`
- A shared lead-page concern in `app/controllers/concerns/`, used by
  `app/controllers/admin/leads_controller.rb` and
  `app/controllers/admin/leads/activities_controller.rb`
- `config/routes.rb`, `config/recurring.yml`
- `app/form_builders/tech_drive_form_builder.rb`
- `app/views/admin/leads/show.html.erb` (a follow-ups partial is fine),
  `app/views/admin/follow_ups/index.html.erb`,
  `app/views/layouts/admin.html.erb`
- `app/mailers/crm_mailer.rb`, `app/views/crm_mailer/follow_up_reminder.{html,text}.erb`
- `app/jobs/follow_up_reminder_job.rb`
- Specs: `spec/factories/follow_ups.rb`, `spec/models/follow_up_spec.rb`,
  `spec/models/lead_spec.rb`, `spec/policies/admin/follow_up_policy_spec.rb`,
  `spec/requests/admin/follow_ups_spec.rb`,
  `spec/requests/admin/leads/follow_ups_spec.rb`,
  `spec/requests/admin/leads/follow_ups/completions_spec.rb`,
  `spec/jobs/follow_up_reminder_job_spec.rb`,
  `spec/mailers/crm_mailer_spec.rb`,
  `spec/mailers/previews/crm_mailer_preview.rb`,
  `spec/system/lead_follow_ups_spec.rb`
- `docs/authorization.md`, `docs/database-schema.md`, `docs/integrations.md`

## Data / contracts

- **Table** `follow_ups`. Columns as in step 1. A follow-up is pending until
  it is done. Being done sets `completed_at` and `completed_by_id` together,
  which the database check enforces. A follow-up is never reopened and never
  deleted, and there is no destroy route. `reminder_sent_at` is set at most
  once.
- **Who can be given a follow-up** (`Lead#follow_up_assignees`): active users
  with an active staff membership who are either a lead manager (admin, or
  `can_manage_leads`) or this lead's assignee. These are exactly the people
  who can open the lead.
  - Managers choose from this list.
  - Everyone else gets the follow-up themselves. They are always on the list,
    because the lead scope shows them only the leads assigned to them.
  - The reminder job applies the same check when it runs (rule 6 in
    `docs/authorization.md` § 5).
- **Routes and parameters:**
  - `POST /admin/leads/:lead_id/follow-ups` takes `follow_up[due_at]`,
    `follow_up[note]`, and `follow_up[assigned_to_id]`. The assignee field is
    used for managers only.
  - `POST /admin/leads/:lead_id/follow-ups/:follow_up_id/completion` takes an
    optional `return_to=my_follow_ups`.
  - `GET /admin/follow-ups[?page=N]`.
- **Responses:**
  - Staff check failures are 403 before any lookup.
  - A lead outside the scope, or another lead's follow-up id, is a 404.
  - An invalid create is a 422 with the error summary.
  - On an archived lead, adding answers 422 and Mark done redirects with an
    alert. Both say "Restore this lead before changing its follow-ups."
- **Times:**
  - Due times are entered in a `datetime-local` field without seconds and
    parsed in the app's time zone (`Pacific/Auckland`).
  - They are shown with `l(time, format: :long)` inside
    `<time datetime="ISO8601">`.
  - An unparseable value becomes nil, which gives "can't be blank".
  - A past due time is allowed; its reminder goes out on the next run.
- **Text:** the note, contact names, company names and user names are
  escaped plain text in every view and in both email parts.
- **Reminders:**
  - The job runs hourly in production.
  - The email is sent once, at the first run at or after `due_at`.
  - The claim (`reminder_sent_at`) commits before the email is enqueued. A
    crash between the two loses that reminder; it never sends it twice.
  - If the email job can't be enqueued, `TracksDelivery` records the
    delivery as failed and reports the error.
  - Won and lost leads still get reminders. Archived leads do not, and their
    follow-ups are left off My follow-ups until the lead is restored.
- **Email log:** a reminder's `email_deliveries` row has `record_type`
  `FollowUp`. The admin email log links only `Lead` rows, so this row shows
  without a link. That is acceptable.

## Testing

- Baseline, run while writing this spec: `bundle exec rspec` gave 1374
  examples and 0 failures, in 1 minute 35 seconds. `AGENTS.md` declares no
  separate Verify command; `bin/ci` wraps the same checks.
- Per step: the focused specs named in its "Done when", plus `bin/rubocop` on
  the changed files.
- After step 1: run `bin/rails db:test:prepare`.
- At the end: the full `bundle exec rspec`, which needs
  `bin/rails tailwindcss:build` for the system specs, then `bin/rubocop` and
  `bin/brakeman --no-pager`.
- Time-dependent specs use `travel_to` or `freeze_time`. Job specs use
  `ActiveJob::TestHelper`.

## Notes for the AI

- Follow the lead controllers' pattern:
  - authorize before any lookup;
  - load the lead through `policy_scope([:admin, Lead])`;
  - load children through the lead;
  - use the `flash[:scroll_to]` section focus.
- Reuse the existing components: `card`, `badge`, `empty_state`, `button`
  and `pagination`.
- `docs/project-plan.md` sketches `resources :follow_ups, only: %i[create update]`
  and `CrmMailer.follow_up_reminder`. The repository has since replaced
  `member` actions with small nested resources (`stage`, `assignment`,
  `archive`), so completion is a `completion` resource. The mailer and job
  names stay as documented.
- `AssignmentsController` hands work to a job only after the lock's
  transaction commits. Do the same in the reminder job.
- Recurring jobs are scheduled in production only. To try reminders in
  development, run `FollowUpReminderJob.perform_now` in `bin/rails console`,
  then read the email at `/letter_opener`.
- Do not add a `LeadActivity` kind, a notification event or a new gem.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":23745,"specSha256":"a4265ee67cd547263eef7416d9ff58628ac6e06e7d0971b574c62f17258455c1","branch":"refs/heads/feature/follow-ups-and-reminders","head":"84527f9327e437dcce8151268124ed30ff66ed90","baseRef":"refs/heads/main","baseCommit":"e00ba36f4bd1187be7b137ca3a9027a6b40c52a7","sourceTree":"5b3581e44eafe9401f1c264aa46d16a63cd0eb5a","landing":"local-merge","absentOptional":[]} -->

## Findings

### 20/F-42 [P2] closed - A crafted due time before 4713 BC raises a 500 instead of a 422

**File:** app/models/follow_up.rb:21 (also app/controllers/admin/leads/follow_ups_controller.rb:12)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: security, quality)
**Why it matters:** Step 1 says "A crafted value must answer 422, not cause a database error", and the comment above the validation says "Four-digit years only". The comparison sets only an upper bound (`less_than: Time.zone.local(10_000)`), and the time-zone-aware cast accepts signed years. A scratch request probe (outside the repo, then deleted), signed in as the administrator, posted `follow_up[due_at]=-4714-01-01T00:00` with a valid assignee. Validation passed, and the insert raised `ActiveRecord::StatementInvalid` (`PG::DatetimeFieldOverflow: timestamp out of range`), because Postgres timestamps start at 4713 BC. Test mode uses `show_exceptions = :rescuable` and the request still raised, so production answers 500. In the same probe, `-4712-01-02T00:00` and `0001-01-01T00:00` saved and redirected. `10000-01-01T00:00`, a 200-character value and `9999-12-31T23:59-12:00` answered 422. Nothing is stored. Any active staff member can reach the form, but the value needs a hand-built request, because the browser's datetime-local input starts at year 0001. This is the same broken contract as 18/F-39 on the lead list. It affects an internal form and is not a security break.
**Suggested fix:** Bound both ends to the four-digit years the comment promises, for example `comparison: { greater_than_or_equal_to: -> { Time.zone.local(1) }, less_than: -> { Time.zone.local(10_000) }, message: "must be a real date and time" }`. Add `-4714-01-01T00:00` and `-99999-01-01T00:00` to the crafted values in `spec/models/follow_up_spec.rb:30` and to the out-of-range example at `spec/requests/admin/leads/follow_ups_spec.rb:63`. No current requirement is lost: a due time before year 1 was never meaningful, and year 0001 itself still saves.
**Resolution:** Fixed in feature 20 step 6. `FollowUp` now bounds `due_at` at both ends, from `Time.zone.local(1)` up to but not including `Time.zone.local(10_000)` (`app/models/follow_up.rb`), with the same "must be a real date and time" message, and the "Due" field gets `min="0001-01-01T00:00"` to match its `max`. `spec/models/follow_up_spec.rb` refuses `0000-12-31T23:59`, `-4714-01-01T00:00` and `-99999-01-01T00:00` and saves `0001-01-01T00:00` and `9999-12-31T23:59`; `spec/requests/admin/leads/follow_ups_spec.rb` answers 422 with the error summary for `-4714-01-01T00:00`. Awaiting re-review. Re-reviewed 2026-12-12 by /audit independent (target 3fa6907): closed. The original defect is gone. `app/models/follow_up.rb:22` now bounds `due_at` from `Time.zone.local(1)`, and a scratch request probe (outside the repo, then deleted) answered 422 with nothing stored for `-4714-01-01T00:00`, `-0001-12-31T23:59`, `0000-01-01T00:00`, `0001-01-01T00:00+14:00`, `1 Jan 4714 BC` and a 21-digit negative year. The repair introduced no new defect. `0001-01-01T00:00` saves (Postgres stores it as `0001-12-31 12:20:56 BC`, because the zone's LMT offset puts it in 1 BC in UTC), reads back unchanged, and renders on the lead page, on My follow-ups and in the reminder email. The field renders `min="0001-01-01T00:00"` and `max="9999-12-31T23:59"` with no seconds. A different crafted value, `infinity`, still answers 500 by another route that predates this repair; it is recorded as F-46.

### 20/F-46 [P2] closed - A crafted `infinity` due time crashes the 422 page with a 500

**File:** app/models/follow_up.rb:22 (also app/views/admin/leads/_follow_ups.html.erb:13, spec/requests/admin/leads/follow_ups_spec.rb:64)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: security, tests)
**Why it matters:** Step 1 says "A crafted value must answer 422, not cause a database error", and the Data contract says "An unparseable value becomes nil, which gives can't be blank". The Postgres timestamp type casts the exact strings `infinity` and `-infinity` to `Float::INFINITY` and `-Float::INFINITY` instead of nil. The comparison validation then raises `ArgumentError` ("comparison of Float with ActiveSupport::TimeWithZone failed"), which `ComparisonValidator` turns into two raw error messages, so the create takes the 422 path. Re-rendering the form then calls `strftime` on the Float in `datetime_field` and raises `ActionView::Template::Error` (`NoMethodError`). A scratch request probe (outside the repo, then deleted), signed in as the administrator, posted `follow_up[due_at]=infinity` and `-infinity`. Both raised under test mode's `show_exceptions = :rescuable`, so production answers 500. Nothing is stored. This defect predates the F-42 repair: with only the old upper bound, the comparison raised the same way. Any active staff member can reach the form, but the value needs a hand-built request. This is the same contract and impact as F-42 and 18/F-39, so it is graded the same. The crafted values in the request spec (`spec/requests/admin/leads/follow_ups_spec.rb:64`) and the model spec (`spec/models/follow_up_spec.rb:30`) do not include it.
**Suggested fix:** Treat a cast value that is not a time as blank, so it gives "can't be blank" like any other unparseable value. For example, add `normalizes :due_at, with: ->(due_at) { due_at if due_at.acts_like?(:time) }` to `FollowUp`. In the same scratch process, this one line made both values answer 422 with "Due can't be blank", and a normal due time still saved and read back unchanged. Add `infinity` and `-infinity` to the crafted values in both specs. No current requirement is lost.
**Resolution:** Fixed in feature 20 step 7. `FollowUp` now normalizes `due_at` so any cast value that is not a time becomes nil (`normalizes :due_at, with: ->(due_at) { due_at if due_at.acts_like?(:time) }` in `app/models/follow_up.rb`), so `infinity` and `-infinity` give "Due can't be blank" like any other unparseable value. `spec/models/follow_up_spec.rb` checks both are blank, and `spec/requests/admin/leads/follow_ups_spec.rb` answers 422 with "Due can't be blank" and an empty due field for both. Awaiting re-review. Re-reviewed 2026-12-12 by /audit independent (fresh subagent, target 84527f9): closed. The original defect is gone. `app/models/follow_up.rb:19` turns any cast value that is not a time into nil. A scratch request probe (outside the repo, then deleted), signed in as the administrator, posted 34 crafted due times. These included `infinity`, `-infinity`, `Infinity`, `INFINITY`, ` infinity`, `infinity BC`, `-infinity BC`, `NaN`, `epoch`, `allballs`, `1e309`, `5000000 BC`, a 20-digit BC year and a 10,000-character value. Each one answered 422 or saved a time between the years 1 and 9999 and redirected. None raised. An array or hash `due_at` and multiparameter `due_at(1i)` keys answered 422, and a non-hash `follow_up` answered 400. The repair introduced no new defect. The normalizer also runs on the reminder job's `due_at: ..now` condition, and the job's "due exactly now" and once-only examples still pass, as does the full suite (1471 examples).

### 20/F-47 [P3] closed - The email log titles reminders "CrmMailer#follow_up_reminder" and still says it lists only enquiry emails

**File:** app/models/email_delivery.rb:7 (also app/views/admin/email_deliveries/index.html.erb:7 and :58)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: quality)
**Why it matters:** Every reminder writes an `email_deliveries` row, and the administrator's email log titles each row with `EmailDelivery#display_name`. `NAMES` covers only the two `EnquiryMailer` actions, so the fallback shows the class and method name. A scratch request probe (outside the repo, then deleted) sent a reminder and opened `/admin/email-deliveries`. The card heading read "CrmMailer#follow_up_reminder", under the subtitle "Every email about an enquiry, newest first." The empty state also says "Emails about enquiries will appear here". The spec accepted that reminder rows show without a link, but not a developer-facing name or a page that no longer describes its contents. Delivery, status and the recipient are shown correctly.
**Suggested fix:** Add `"CrmMailer#follow_up_reminder" => "Follow-up reminder"` to `EmailDelivery::NAMES`. Reword the subtitle and empty state to cover all tracked email, for example "Every tracked email, newest first." No current requirement is lost.
**Resolution:** Fixed in feature 20 step 7. `EmailDelivery::NAMES` now names `CrmMailer#follow_up_reminder` "Follow-up reminder", and the email log's subtitle and empty state read "Emails about enquiries and follow-ups" (only `EnquiryMailer` and `CrmMailer` are tracked). Covered by `spec/models/email_delivery_spec.rb` and `spec/requests/admin/email_deliveries_spec.rb`, which also checks a reminder row shows no link. Awaiting re-review. Re-reviewed 2026-12-12 by /audit independent (fresh subagent, target 84527f9): closed. `EmailDelivery::NAMES` (`app/models/email_delivery.rb:9`) now names `CrmMailer#follow_up_reminder` "Follow-up reminder". The subtitle and empty state (`app/views/admin/email_deliveries/index.html.erb:7` and `:58`) now read "Emails about enquiries and follow-ups". That wording is accurate, because only `EnquiryMailer` and `CrmMailer` include `TracksDelivery`. The request spec shows a reminder row titled "Follow-up reminder" with no link, and asserts both new strings. The repair introduced no new defect.

## Independent review

**Status:** passed
**Target commit:** 84527f9327e437dcce8151268124ed30ff66ed90
**Base commit:** e00ba36f4bd1187be7b137ca3a9027a6b40c52a7
**Base ref:** main
**Spec hash:** a4265ee67cd547263eef7416d9ff58628ac6e06e7d0971b574c62f17258455c1
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-12-11T23:20:45Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-11T23:29:42Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`, `git ls-files --error-unmatch blueprint/context/current-feature.md`: pass. The target, merge base and spec hash match the request. The spec is tracked, and only `blueprint/context/review.md` and `blueprint/context/findings.md` differ from the target.
- `bin/rails tailwindcss:build`: pass
- `bin/rails db:test:prepare`: pass
- `bundle exec rspec`: pass (1471 examples, 0 failures, system specs included)
- `bin/rubocop`: pass (330 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- `bundle exec rspec <scratch probe outside the repo>`: pass (5 examples: crafted due times, migration down and up in a rolled-back transaction, a candidate completed mid-run, completion after a reminder, and escaping with a deactivated assignee)
- `bundle exec rspec -r <scratch view-path mutation> <check example> <lead, notes, follow-up, completion, My follow-ups and follow-up system specs>`: 141 examples, 0 failures with the mutation confirmed active (evidence for F-48)
- `bin/bundler-audit`: unavailable (not run, because it may fetch its advisory database; the delta changes no gems)
- `bin/importmap audit`: unavailable (not run, because it is network-backed; the delta changes no importmap pins)
- `bin/ci`: unavailable (not run as one command; its CSS build, test database, RuboCop, Brakeman and RSpec steps ran individually above)

## Evidence

- Delta `e00ba36..84527f9`: 45 files, +1842/-33, reviewed in full against the feature 20 spec. That covers the migration and schema, the `FollowUp` and `Lead` models, the policy, three controllers, the `Admin::LeadPage` concern, the mailer and its parts, the job and `config/recurring.yml`, routes, the form builder, views, locale, the parameter filter, three docs and every new or changed spec.
- Authorization: all three controllers authorize the class before any lookup. They load the lead only through `Admin::LeadPolicy::Scope`, and the follow-up through `lead.follow_ups`. `choose_assignee?` gates the posted assignee, so non-managers always get `Current.user`. `Lead#follow_up_assignees` matches `staff?`, `staff_can?(:manage_leads)` and the lead scope. The My follow-ups scope is the user's own follow-ups on leads in that scope, minus archived leads. `return_to` is honoured only for the exact value `my_follow_ups`.
- Crafted input: a scratch request probe posted 34 crafted due times, including every `infinity` variant, BC forms, Postgres special words, `1e309` and a 10,000-character value. Every one answered 422 or saved a time between years 1 and 9999, and none raised. Array, hash and multiparameter due times answered 422, and a non-hash `follow_up` answered 400.
- Once-only reminders: the claim re-checks pending, unclaimed, due and current-lead under `FOR UPDATE`, re-checks access through `follow_up_assignees`, and commits `reminder_sent_at` before `CrmMailer.deliver_follow_up_reminder`. A scratch probe completed the candidate between the listing and the lock, and no email was sent. The second-run, skip and restore examples in the job spec pass.
- Escaping: all views and the HTML email use ERB escaping. A `<script>` note rendered escaped on the lead page. The subject is squished and truncated, and a CRLF/Bcc name stays on one line in the mailer spec. The text part is `text/plain`, so it is correctly left unescaped.
- Data integrity: the migration reverses and re-applies cleanly, with three indexes, three RESTRICT foreign keys and `follow_ups_completion_check`. The app has no user or lead hard-delete path that the RESTRICT keys could block. `complete` reloads under a row lock, and no path clears `completed_at` or `reminder_sent_at`.
- Performance: the lead page loads both lists with preloads in the concern, and the view runs no queries. My follow-ups is paginated at 25 per page and preloads leads, which a query-count spec pins. The hourly job does a few queries per candidate, which is proportional for this app.
- Tests: every "Done when" item in steps 1 to 7 has a matching example. The one exception is the migration rollback, which the probe verified instead.
- Ledger: F-46 and F-47 were closed after re-review. F-43, F-44 and F-45 were re-examined and stay open (their code did not change). F-48 was added. F-42 stays closed, and the probe's BC and negative-year values still answer 422.

## Findings

- F-48 [P3] open: no spec fails when Mark done is shown on an archived lead's follow-ups
- F-43 [P3] open, F-44 [P3] open, F-45 [P3] open (re-examined, unchanged)
- F-46 [P2] closed, F-47 [P3] closed (repairs verified)
- No P0 or P1 finding is open or fixed

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run (network-backed), and `bin/ci` was not run as one command. The delta adds no dependencies.
- Two-process concurrency of the reminder job was reasoned from Postgres `FOR UPDATE` re-check semantics and a single-process stale-candidate probe. It was not exercised with truly concurrent runs.
- Rails parses some crafted due-time strings leniently (for example, `1e309` and `2026-W51-2` both became midnight today). They still save as valid in-range times, and the browser's datetime-local input never sends them.

## Try it now

Run or do:

1. Run `bin/dev`, sign in at http://localhost:3000/login as `admin@example.test` with password `development-only-password`. The sign-in code arrives at http://localhost:3000/letter_opener.
2. Open any lead from Leads. If the list is empty, send one enquiry from `/contact` first.
3. Under Follow-ups, add one due a few minutes ago with the note "Send the quote".
4. In `bin/rails console`, run `FollowUpReminderJob.perform_now`.
5. Refresh `/letter_opener`.

Expected:

- The lead page lists the follow-up under Open with an "Overdue" badge and "For Avery Admin".
- `/letter_opener` shows one email to `admin@example.test`, titled "Follow-up due: {lead name}". It says the follow-up was due at the time you entered, shows "Note: Send the quote" and has an "Open the lead" link.
- Running the job a second time adds no new email.

This proves: follow-ups are created and shown on the lead page, and a due follow-up's reminder reaches its assignee exactly once.
