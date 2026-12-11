# Feature: Assignment and live notifications

**From build-plan:** feature 19b
**Build attempt:** 1
**Status:** verified
**Branch:** feature/assignment-and-live-notifications

## Goal

Administrators, and staff with `can_manage_leads`, assign a lead to one staff
member, or unassign it. Every assignment goes on the lead's timeline. Staff
without `can_manage_leads` now see and work on the leads assigned to them, and
only those: in the enquiry list, the lead list, the pipeline and the lead page
(docs/authorization.md §3.1). The lead list gets an assignee column and, for
managers, an assignee filter.

In-app notifications arrive (PRD §16, P3-07):
- a `notifications` table and `Notifications::Notifier`
- a bell in the admin top bar with the unread count, updated live over Turbo
  Streams (ADR-022)
- a notifications page with mark as read and mark all as read
- the first two events: `enquiry.received` and `lead.assigned`

This is the second half of feature 19 (P3-06, P3-07).

Owner decisions (2026-12-10):
- `enquiry.received` is sent for new website enquiries only. Enquiries that
  already exist get no notifications; there is no backfill.
- `enquiry.received` goes to the administrator and every active staff member
  with `can_manage_leads`, worked out when it is sent.

## In scope

**Data**
- Migration `add_assigned_to_to_leads`:
  - `leads.assigned_to_id` (uuid, null, FK -> users)
  - index `(assigned_to_id, stage)`
- Migration `create_notifications`, as `docs/database-schema.md` §4:
  - `recipient_id` (uuid, not null, FK -> users, `ON DELETE CASCADE`)
  - `actor_id` (uuid, null, FK -> users)
  - `event` (string, not null), with a check constraint listing the ten
    documented events, as `lead_activities_kind_check` lists kinds that later
    features use
  - `notifiable_type` (string, not null) and `notifiable_id` (uuid, not null)
  - `params` (jsonb, not null, default `{}`), display data only
  - `read_at` (datetime, null) and timestamps
  - indexes `(recipient_id, read_at, created_at)` and
    `(notifiable_type, notifiable_id)`

**Models**
- `User`:
  - scope `assignable`: active users with an active staff membership (any
    role, the administrator included), ordered by name
  - scope `lead_managers`: the `assignable` users whose membership is the
    administrator's or has `can_manage_leads`, matching
    `staff_can?(:manage_leads)`
  - `has_many :notifications, foreign_key: :recipient_id`
- `Lead`:
  - `belongs_to :assigned_to, class_name: "User", optional: true`
  - when `assigned_to_id` changes to a user, that user must be in
    `User.assignable` ("must be an active staff member"). A later
    deactivation does not make the lead invalid.
  - `assign(to, by:)` under the row lock (Data / contracts)
- `Notification`:
  - `EVENTS`, the ten documented values
  - `belongs_to :recipient`, `belongs_to :actor` (optional) and
    `belongs_to :notifiable, polymorphic: true`
  - scopes `unread` and `newest_first`, and `unread?`

**Authorization**
- `Admin::LeadPolicy`:
  - `index?`, `show?` and `update?` admit every active staff user
    (`user.staff?`)
  - the scope gives managers (`staff_can?(:manage_leads)`) every lead, other
    staff only `where(assigned_to_id: user.id)`, and anyone else none
  - a new `assign?` admits only `staff_can?(:manage_leads)`
- `Admin::LeadActivityPolicy#create?` admits every active staff user. Notes
  still load the lead through the scope, so an unassigned lead is a 404.
- A new `Admin::NotificationPolicy`: `index?` and `update?` admit active
  staff, and the scope is the user's own notifications
  (`where(recipient: user)`).
- The controllers keep the 19a pattern. They authorize the class in the first
  `before_action`, then load records through `policy_scope`. Another staff
  member's lead or notification is a 404.
- So staff without `can_manage_leads`:
  - see the Enquiries and Leads sidebar items
  - see only their assigned leads on the enquiry list, the lead list, the
    archived list and the pipeline
  - can open, move, mark lost, archive, restore and add notes to those leads
  - cannot assign

**Assignment**
- `PATCH /admin/leads/:lead_id/assignment`
  (`Admin::Leads::AssignmentsController#update`), authorized with `assign?`.
  It takes `lead[assigned_to_id]`, where blank means unassign. Every outcome
  redirects to the lead's page:
  - A value that is not blank and not an `assignable` user's id, malformed ids
    included, changes nothing. Alert "Choose someone from the list." The
    lead's current assignee's id is not such a value, even when they are no
    longer `assignable` (F-39).
  - An archived lead changes nothing. Alert "Restore this lead before
    assigning it."
  - The same assignee, including one deactivated since (F-39), or unassigning
    an unassigned lead, changes nothing and writes no timeline entry or
    notification. Notice "<lead> is already
    assigned to <user>." or "<lead> is already unassigned."
  - Otherwise the change is applied. Notice "Assigned <lead> to <user>." or
    "Unassigned <lead>."
- After a successful assignment to someone other than the actor, a
  `lead.assigned` notification is enqueued for the new assignee. Unassigning,
  and assigning yourself, notify no one.

**Lead page**
- The header line shows "Assigned to <name>" or "Unassigned" to everyone who
  can see the lead.
- For `assign?`, on a current lead, an assignment form sits under the stage
  form. It has a select labelled "Assigned to", with "Unassigned" first and
  then the `assignable` users by name and the current assignee selected, and
  an "Assign" button. A current assignee who is no longer `assignable` is
  listed right after "Unassigned" as "<name> (no longer active)" and
  selected, so the unchanged form keeps them (F-39). An archived lead has no
  assignment form.
- Assignment timeline entries (Data / contracts). The empty state's message
  becomes "Notes, stage changes and assignments appear here, newest first."

**Lead list, pipeline and enquiries**
- The current lead list's subtitle stays "Every current lead, whatever its
  source, newest first." for managers. Other staff read "The current leads
  assigned to you, newest first." (F-40). The archived subtitle is unchanged.
- The lead list, current and archived, gets an "Assigned to" column showing
  the name or "Unassigned". The assignee loads with the leads, with no
  per-row query.
- Managers get an "Assigned to" filter:
  - its options are "Anyone" (blank), "Unassigned" (`assignee=none`) and the
    `assignable` users
  - any other value is ignored, like the other filters
  - "Clear filters" removes it, and pagination and the past-the-end redirect
    keep it
- Each pipeline card shows "Assigned to <name>" or "Unassigned". The assignee
  loads with the board's leads.
- For staff without `can_manage_leads`, the empty states without filters
  read:
  - lead list and pipeline: "No leads assigned to you", with the message
    "Leads appear here when someone assigns them to you."
  - enquiry list: "No enquiries assigned to you", with the message "Website
    enquiries appear here when someone assigns them to you."

**Notifications**
- `Notifications::Notifier` with `enquiry_received(lead)` and
  `lead_assigned(lead, to:, by:)`. Each enqueues `NotificationJob` (ADR-023),
  and the job has the notifier deliver, which:
  - works out the recipients at send time (Data / contracts)
  - creates one row per recipient with the event, actor, notifiable and
    display params
  - updates each recipient's bell (below)
- `Public::EnquiriesController#create` calls `enquiry_received` after a
  website enquiry is saved, next to `EnquiryMailer.deliver_for`. The email is
  unchanged.
- The assignment controller calls `lead_assigned` after `Lead#assign`
  returns, so the job is enqueued after the lock's transaction commits.

**Notifications page**
- `GET /admin/notifications` (`Admin::NotificationsController#index`) lists
  the signed-in user's notifications, newest first:
  - 25 per page with `components/pagination` (label "Notification pages")
  - the leads list's past-the-end redirect
- Heading "Notifications". A "Mark all as read" button shows when any are
  unread.
- Each item, in a list labelled "Notifications", has:
  - an icon, and its text as a link to the lead's page
  - the time
  - for unread items, an "Unread" badge and a "Mark as read" button whose
    accessible name includes the text
- `PATCH /admin/notifications/:id/read` marks that notification read. A
  repeat changes nothing. It returns to the same page of the list with no
  flash, scrolled to the item with its link focused, using the
  `flash[:scroll_to]` and `scroll-into-view` pattern from 19a.
- `PATCH /admin/notifications/read_all` marks all the user's unread
  notifications read. It returns to the list with the notice "Marked all
  notifications as read."
- With no notifications, the page shows the empty state "No notifications
  yet" with the message "Leads assigned to you, and new enquiries if you
  manage leads, appear here."
- A notification whose lead the user can no longer open still appears in the
  list. Its link answers 404, like any other lead outside the user's scope.

**Bell and live updates**
- `components/_notification_bell` (`count:`) is a link to the notifications
  page:
  - with id `notification_bell` and a new `bell` icon
  - when `count` is above 0, a badge with the count ("99+" above 99)
  - its accessible name is "Notifications", or "Notifications, <count>
    unread"
- The admin top bar shows the bell before "Sign out", with
  `Current.user.notifications.unread.count`, and a signed
  `turbo_stream_from Current.user, :notifications`. The portal shell gets
  neither.
- The recipient's bell is replaced over `[user, :notifications]` with the
  fresh unread count:
  - after the notifier creates rows
  - after mark as read and mark all as read
- Every open admin tab of that user updates without a reload. The
  notifications list itself is not live.

**Docs**
- `docs/authorization.md`: the lead rows now in effect, a notifications row,
  and a Feature 19b paragraph.
- `docs/database-schema.md`: `leads.assigned_to_id` and its index, the
  `notifications` table and its event check, and the migration plan.
- `docs/design-system.md`: the notification bell row and the top bar line.

## Out of scope

- Any backfill of notifications for existing enquiries (owner decision).
- Email notifications from the notifier, notification preferences and the
  `notification_preferences` table. The enquiry email stays as 16b built it.
- Events other than `enquiry.received` and `lead.assigned`, and client
  (portal) notifications.
- A live notifications list, toasts for new notifications, and deleting or
  expiring notifications.
- Assigning from the pipeline or the list, bulk assignment, and assigning a
  lead to more than one person.
- Follow-ups (20), proposals (21+), conversion (23), and the dashboard's own
  workload (P3-16).
- Audit log events for assignment. They are not in `docs/authorization.md`
  §7, and the timeline is the record.

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`.
Implement every step in order and run that step's checks. Then present one
review packet for the whole feature. Don't pause for approval between steps or
create checkpoint commits. `/complete` makes the single feature commit.

Gates (`qualityGates.regular`):
- Audit and check are manual.
- Independent review is `when-sensitive`. This feature adds migrations, widens
  who can see leads and adds realtime streams, so expect
  `/audit independent current` before `/complete`.
- The try guide is `when-testable`.

## Build steps

- [x] **1. Assignment and notification data.**
  - Add both migrations, the `User` scopes and association, `Lead`
    assignment (`belongs_to`, the assignable validation and `assign`), the
    `Notification` model and its factory, and a lead factory trait
    `:assigned`.
  - Done when model specs pass for:
    - `User.assignable` and `User.lead_managers`, with active and deactivated
      users and memberships, the administrator, flags and a client user
    - `assign`: it assigns, reassigns and unassigns, and writes one
      `assignment` entry with the right metadata. It does nothing for the
      same assignee, refuses an archived lead and a user who is not
      assignable, and leaves an existing assignee valid after deactivation.
    - `Notification`: validations, the event check and the FK cascade in the
      database, `unread` and `newest_first`
  - Also done when `bin/rails db:migrate`, `db:rollback STEP=2` and
    `db:migrate` run cleanly.
- [x] **2. Staff see their assigned leads.**
  - Change `Admin::LeadPolicy` and `Admin::LeadActivityPolicy`, add `assign?`,
    and add the staff empty states.
  - Update the existing request specs that expected 403 for staff without
    `can_manage_leads`. Those staff now get the scoped page, or 404 for a
    lead not assigned to them.
  - Done when policy specs cover every predicate and the scope for the
    administrator, `staff_leads`, `staff_sam` with and without an assigned
    lead, a deactivated staff user and a client user.
  - Also done when request specs show `staff_sam`:
    - seeing only their assigned lead on the enquiry list, the lead list, the
      archived list and the pipeline
    - opening that lead, moving it and adding a note
    - getting 404 for another lead
- [x] **3. Assign from the lead page.**
  - Add the route, `Admin::Leads::AssignmentsController`, the header line,
    the form and the assignment timeline items.
  - Done when request specs cover:
    - each outcome and its flash
    - the 403 for `staff_sam` and the 404 for a lead outside the scope
    - a malformed id
    - the form only for `assign?`, on current leads
    - the timeline titles
    - `<script>` in names rendered as text
- [x] **4. Assignee on the list and the board.**
  - Add the column, the managers' filter and the card line, loading the
    assignee with the leads.
  - Done when request specs cover:
    - the column
    - the filter: a user, "Unassigned", an ignored value, and keeping it
      through pagination and on the archived list
    - no filter for `staff_sam`
    - the card line
    - query counts that stay equal for one lead and several, on the list and
      the pipeline
- [x] **5. The notifier and both events.**
  - Add `Notifications::Notifier`, `NotificationJob` and the two calls.
  - Done when specs show:
    - a website enquiry enqueues the job. Performing it creates one
      `enquiry.received` row for each lead manager, and none for `staff_sam`,
      deactivated users or clients.
    - an assignment to someone else enqueues `lead.assigned`. Performing it
      notifies that assignee once.
    - no job or row for an unassign, a self-assignment or a no-op
    - nothing is written when the assignee changed, or was deactivated,
      before the job ran
    - the params hold the display data in Data / contracts
- [x] **6. Notifications page.**
  - Add the policy, the routes, `Admin::NotificationsController`, the page,
    and a helper for each notification's icon and text.
  - Done when request specs cover:
    - the user's own list, newest first, and pagination
    - another user's notification answering 404 on read
    - mark as read: once only, staying on the same page with the item in
      focus
    - mark all as read and its notice
    - the empty state
    - refusals for client and signed-out users
    - `<script>` in params rendered as text
- [x] **7. The bell, live.**
  - Add the `bell` icon, `components/_notification_bell`, the top bar
    placement with `turbo_stream_from`, and the broadcasts. Check the Turbo
    broadcast API (`Turbo::StreamsChannel.broadcast_replace_to`) with
    Context7 before writing it.
  - Done when request specs show:
    - the count and accessible name in the admin top bar, at 0, 3 and over
      99
    - no bell in the portal
    - a signed stream tag for the signed-in user only
  - Also done when specs show that delivering, mark as read and mark all as
    read broadcast a replacement of `notification_bell` to
    `[recipient, :notifications]` with the new count.
- [x] **8. Browser journey and docs.**
  - Add `spec/system/lead_assignment_spec.rb`, which runs this journey:
    - `staff_sam` has the notifications page open in one session
    - in another session, `staff_leads` assigns a lead to Sam from the lead
      page
    - after the job runs, Sam's bell shows 1 without a reload
    - Sam follows the notification to the lead, comes back, marks it read,
      and the bell clears
    - Sam sees only that lead on the list and the board
  - Run `expect_wcag_clean` on the lead page with the assignment form and on
    the notifications page. If the test cable adapter doesn't deliver
    broadcasts to the browser, stop and report it rather than change the
    adapter.
  - Update the three docs.
  - Done when the system spec and `bundle exec rspec` pass, `bin/rubocop`
    reports no offenses and `bin/brakeman --no-pager` reports no warnings.
- [x] **9. Repair review findings F-39 and F-40.**
  - F-39: list a current assignee who is no longer `assignable` as "<name>
    (no longer active)", selected, right after "Unassigned"; the assignment
    controller treats that id as the same assignee.
  - F-40: give staff without `can_manage_leads` the subtitle "The current
    leads assigned to you, newest first." on the current lead list.
  - Done when request specs show:
    - the deactivated assignee's option, selected, and submitting it
      unchanged answering "<lead> is already assigned to <name>." with no
      timeline entry or job, while any other deactivated user is still
      refused
    - both subtitles
  - Then mark F-39 and F-40 `fixed` and rerun the final gate.

## Files / areas

- `db/migrate/<timestamp>_add_assigned_to_to_leads.rb`,
  `db/migrate/<timestamp>_create_notifications.rb`, `db/schema.rb`
- `app/models/user.rb`, `app/models/lead.rb`, `app/models/notification.rb`
- `spec/factories/leads.rb`, `spec/factories/notifications.rb`,
  `spec/models/user_spec.rb`, `spec/models/lead_spec.rb`,
  `spec/models/notification_spec.rb`
- `app/policies/admin/lead_policy.rb`,
  `app/policies/admin/lead_activity_policy.rb`,
  `app/policies/admin/notification_policy.rb`, and their specs
- `config/routes.rb`
- Controllers:
  - `app/controllers/admin/leads/assignments_controller.rb`
  - `app/controllers/admin/notifications_controller.rb`
  - `app/controllers/admin/leads_controller.rb` (filter, preload)
  - `app/controllers/admin/leads/pipelines_controller.rb` (preload)
  - `app/controllers/public/enquiries_controller.rb` (one call)
- `app/services/notifications/notifier.rb`, `app/jobs/notification_job.rb`
- `app/helpers/lead_activities_helper.rb`,
  `app/helpers/notifications_helper.rb`, `app/helpers/icon_helper.rb` (`bell`)
- Views: `admin/leads/show`, `admin/leads/index`, `admin/leads/pipelines/show`
  and `_card`, `admin/enquiries/index`, `admin/notifications/index`,
  `components/_notification_bell`, `layouts/shared/_app_shell` and
  `layouts/admin`
- Specs:
  - `spec/requests/admin/leads/assignments_spec.rb`
  - `spec/requests/admin/notifications_spec.rb`
  - `spec/services/notifications/notifier_spec.rb`
  - the existing lead, enquiry, pipeline, stage, loss, archive and activity
    request specs
  - `spec/requests/public/enquiries_spec.rb`
  - helper specs
  - `spec/system/lead_assignment_spec.rb`
- `docs/authorization.md`, `docs/database-schema.md`, `docs/design-system.md`

## Data / contracts

**`Lead#assign(to, by:)`**
- `to` is a `User` or nil, and `by` is the signed-in user. It runs in
  `with_lock`, and reads the lead only after `lock!` reloads it.
- It returns true when the assignee changed or already matched. It returns
  false, with `errors`, for an archived lead or a user who is not assignable.
- On a change, in the same transaction, it sets `assigned_to`, saves, and
  creates
  `lead_activities(kind: "assignment", actor: by, occurred_at: Time.current,
  metadata: { "from_id", "from_name", "to_id", "to_name" })`, with nil for an
  empty side. The names are copied so the timeline needs no user lookups.
- An archived lead gets the base error "Restore this lead before assigning
  it."

**Assignment timeline items**

| Entry | Icon | Title |
|---|---|---|
| nil to a user | `users` | Assigned to <to_name> |
| a user to another | `users` | Reassigned from <from_name> to <to_name> |
| a user to nil | `users` | Unassigned from <from_name> |

The meta is the actor's name, as for other entries.

**Recipients, at send time**
- `enquiry.received`: `User.lead_managers`, with a nil actor.
- `lead.assigned`: the assignee passed in, only when all of these hold:
  - the lead's `assigned_to_id` still equals theirs
  - they are still `assignable`
  - they are not the actor

**Notification params** (display only, rendered as escaped text)
- `enquiry.received`: `{ "contact_name", "service_label" }`. The text is "New
  enquiry from <contact_name>", with the service label as a second line when
  present. Icon `inbox`.
- `lead.assigned`: `{ "contact_name", "actor_name" }`. The text is
  "<actor_name> assigned you <contact_name>". Icon `users`.
- Both link to `admin_lead_path(notification.notifiable_id)`.

**`NotificationJob`**
- `perform(event, lead, actor: nil, recipient: nil)` delivers through the
  notifier. It creates the rows in one transaction, then broadcasts.
- There are no automatic retries, so a retry can never duplicate rows. The
  job is discarded on `ActiveJob::DeserializationError`.

**Routes, inside `namespace :admin`**
```ruby
resources :leads, only: %i[ index show ] do
  scope module: :leads do
    # ...19a routes...
    resource :assignment, only: :update     # admin_lead_assignment_path(lead)
  end
end
resources :notifications, only: :index do
  member { patch :read }                    # read_admin_notification_path(n)
  collection { patch :read_all }            # read_all_admin_notifications_path
end
```

**Params**
- `params.expect(lead: [ :assigned_to_id ])`, looked up with
  `User.assignable.find_by(id:)`.
- The list's `assignee` filter accepts `none` or an `assignable` user's id.
- The read action keeps `page` only when it is a positive integer.

**Streams**
- The stream name is `[user, :notifications]`. It is rendered, signed by
  `turbo_stream_from`, only in the admin shell for the signed-in user.
- The payload is a `replace` of `#notification_bell` with
  `components/notification_bell` rendered with `count:` only. It must not
  depend on `Current` or the request.

## Testing

RSpec, as declared in `AGENTS.md`.
- Model specs (step 1), policy specs (step 2), and request specs per
  controller, using the `world` helpers and `sign_in_as`.
- Service and job specs for the notifier, with `have_enqueued_job` and
  `perform_enqueued_jobs`.
- Broadcast specs with the Turbo or Action Cable test helpers, chosen in step
  7.
- The system spec uses two Capybara sessions for the live bell. It relies on
  the cable `test` adapter, which builds on the async adapter; step 8 proves
  this works.
- The final gate is `bundle exec rspec`, after `bin/rails tailwindcss:build`.
  The baseline on 2026-12-10 was 1262 examples, 0 failures.

## Notes for the AI

- Reuse what exists:
  - the 19a pattern: `with_lock` in the model, class authorization first,
    `policy_scope` lookups and `params.expect`
  - `components/empty_state`, `components/pagination`,
    `components/timeline` and `status_badge`
  - the leads list's filter reading and past-the-end redirect
  - the `flash[:scroll_to]` and `scroll-into-view` focus pattern
  - `EnquiryMailer.deliver_for`, unchanged
- `User.lead_managers` must agree with `staff_can?(:manage_leads)`. Test both
  on the same users.
- Broadcast partials render outside a request. Pass the count, and use no
  `Current`, `policy` or session helpers.
- Never put notification params or names into HTML unescaped.
- Don't add email delivery, preferences, other events, portal notifications
  or a live list.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":24167,"specSha256":"6bec31bfa1d576323c4d02e1bd2dd3ef1ac6b7786064805957a8ca267edc14e3","branch":"refs/heads/feature/assignment-and-live-notifications","head":"3cfdf6f338efe00bddfda4632f349dae0a26f030","baseRef":"refs/heads/main","baseCommit":"5aa9419eb64a399f6b0ed8a9b46dbb4c7f47e40f","sourceTree":"7f5d7cfece79650b743e2d7724cd07d9e62adba4","landing":"local-merge","absentOptional":[]} -->

## Findings

### 19b/F-39 [P3] closed - The assignment select shows "Unassigned" for a lead whose assignee was deactivated, so pressing Assign unassigns them

**File:** app/views/admin/leads/show.html.erb:46 (also app/controllers/admin/leads/assignments_controller.rb:12)
**Found:** 2026-12-10 by /audit independent (scope: current; lens: quality)
**Why it matters:** The spec asks for the select "with the current assignee selected", and the `Lead` contract keeps a deactivated assignee valid ("A later deactivation does not make the lead invalid"), so this state is expected. The options come only from `User.assignable`, which leaves out the deactivated assignee, so no option is `selected` and the browser shows the first one, "Unassigned". The header above still reads "Assigned to <name>". A scratch request probe (outside the repo) confirmed this. For a lead assigned to "Dee Gone", who was deactivated later, the header read "Assigned to Dee Gone" and the select had no selected option. Submitting the form as rendered answered "Unassigned Priya Patel." and cleared the assignee. A manager who presses Assign without touching the select unassigns the lead without meaning to. The notice and timeline entry make it visible, and nothing is lost that cannot be reassigned, so the impact is small.
**Suggested fix:** When `@lead.assigned_to` is not in `User.assignable`, add it as the selected option, labelled for example "Dee Gone (no longer active)". Submitting that unchanged then answers "Choose someone from the list." and changes nothing. Alternatively, have the controller treat an id equal to `lead.assigned_to_id` as the existing "is already assigned" no-op before the `assignable` lookup. Add a request example with an assignee who was deactivated later. No current requirement is lost.
**Resolution:** Fixed 2026-12-10 in spec step 9. `app/views/admin/leads/show.html.erb` lists a current assignee who is no longer `assignable` right after "Unassigned" as "<name> (no longer active)", selected. `Admin::Leads::AssignmentsController#update` treats that id as the same assignee, so the unchanged form answers "<lead> is already assigned to <name>." and writes no timeline entry or job, while any other deactivated user is still refused with "Choose someone from the list." Covered by the new examples in `spec/requests/admin/leads_spec.rb` and `spec/requests/admin/leads/assignments_spec.rb`, which fail on the checkpoint code.
Closed 2026-12-10 by /audit independent (fresh subagent, target 3cfdf6f). Re-examined `app/views/admin/leads/show.html.erb:44-48` and `app/controllers/admin/leads/assignments_controller.rb:13`. The view adds "<name> (no longer active)" only when the current assignee is missing from `User.assignable`, so the unchanged form submits that id. The controller maps an id equal to `lead.assigned_to_id` to `lead.assigned_to`, and `Lead#assign` returns true as a no-op, with no timeline entry or job. Any other id still goes through `User.assignable.find_by`, so a non-assignable user can't be newly assigned. If another request reassigns the lead between the lookup and the row lock, `Lead#assign` fails the `assignee_assignable` validation and redirects with an alert, so nothing is written. The examples "keeps an assignee deactivated since in the list, chosen and marked no longer active" and "keeps an assignee deactivated since when the form comes back unchanged, but refuses any other" pass. The repair adds no defect. Its choice-building in the view is recorded separately as F-41, a consistency point.

### 19b/F-40 [P3] closed - The lead list tells staff who see only their assigned leads that it shows "Every current lead"

**File:** app/views/admin/leads/index.html.erb:9
**Found:** 2026-12-10 by /audit independent (scope: current; lens: quality)
**Why it matters:** Since this feature, staff without `can_manage_leads` see only the leads assigned to them (docs/authorization.md §3.1). The spec gives them their own empty states ("No leads assigned to you"), but the list's subtitle is unconditional: "Every current lead, whatever its source, newest first." A scratch request probe (outside the repo) signed in as `staff_sam`, with one lead assigned to him and one not. It showed that subtitle above a single row. A staff member can read this as "the business has only these leads". The scoping is correct; only the copy overstates it. The pipeline and enquiry subtitles are neutral and need no change.
**Suggested fix:** When `policy([ :admin, Lead ]).assign?` is false, show a subtitle such as "The current leads assigned to you, newest first." Keep the archived subtitle, which is already neutral. Add one assertion to the existing "shows staff who cannot manage leads only their assigned leads" request example. No current requirement is lost.
**Resolution:** Fixed 2026-12-10 in spec step 9. `app/views/admin/leads/index.html.erb` shows staff without `can_manage_leads` the subtitle "The current leads assigned to you, newest first."; managers keep "Every current lead, whatever its source, newest first." and the archived subtitle is unchanged. Covered by an assertion in the "shows staff who cannot manage leads only their assigned leads" example in `spec/requests/admin/leads_spec.rb`, which fails on the checkpoint code.
Closed 2026-12-10 by /audit independent (fresh subagent, target 3cfdf6f). Re-examined `app/views/admin/leads/index.html.erb:8-16`. The archived subtitle comes first, then managers (`assign?`, which is `staff_can?(:manage_leads)`, the same test `Admin::LeadPolicy::Scope` uses to return every lead) keep "Every current lead, whatever its source, newest first." Everyone else reads "The current leads assigned to you, newest first." The subtitle therefore always matches the scope behind the list. The example "shows staff who cannot manage leads only their assigned leads, current and archived" asserts the staff subtitle and passes; the manager examples still pass. The repair adds no defect.

## Independent review

**Status:** passed
**Target commit:** 3cfdf6f338efe00bddfda4632f349dae0a26f030
**Base commit:** 5aa9419eb64a399f6b0ed8a9b46dbb4c7f47e40f
**Base ref:** main
**Spec hash:** 6bec31bfa1d576323c4d02e1bd2dd3ef1ac6b7786064805957a8ca267edc14e3
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-10T01:11:45Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-10T01:19:20Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --short --untracked-files=all`: pass (target, merge base and spec hash match the request; spec tracked; only `blueprint/context/review.md` and `blueprint/context/findings.md` differ from the target)
- `bin/rails tailwindcss:build`: pass
- `bin/rails db:test:prepare`: pass
- `bundle exec rspec`: fail (1374 examples, 33 failures, all in `spec/system`, every one `Selenium::WebDriver::Error::InvalidSessionIdError` after Chrome closed its DevTools connection mid-run; no assertion failed, and the 1341 other examples passed)
- `bundle exec rspec spec/system/lead_assignment_spec.rb`: pass (1 example, 0 failures)
- `bundle exec rspec spec/system`: pass (62 examples, 0 failures)
- `bin/rubocop`: pass (311 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- `bin/bundler-audit`: unavailable (not run; may fetch its advisory database)
- `bin/importmap audit`: unavailable (not run; network-backed)
- `bin/ci`: unavailable (not run as one command; its RuboCop, Brakeman, test database, CSS build and RSpec steps were run individually above)

## Evidence

- Delta `5aa9419..3cfdf6f`: 56 files, +2424/-152, reviewed in full against spec 19b (data, models, policies, four controllers, notifier and job, views, helpers, migrations and schema, three docs, specs).
- Authorization: each admin controller that touches leads (enquiries, leads, pipeline, stages, losses, archives, activities, assignments) authorizes the class first and loads leads only through `Admin::LeadPolicy::Scope`. No other app code reads leads under the widened `index?`/`update?`, and the dashboard shows no lead data. `assign?` matches `staff_can?(:manage_leads)`, and `User.lead_managers` is specced against `staff_can?` on the same users.
- Notifications: `Admin::NotificationPolicy::Scope` limits each user to their own rows, so another user's notification is a 404 on read. `read_all` updates only the scoped unread rows. The bell stream is `turbo_stream_from Current.user, :notifications` (signed, verified in spec to name only the signed-in user). The cable connection rejects unauthenticated, deactivated and MFA-pending sessions, and the portal renders no stream.
- Input and output: `params.expect(lead: [ :assigned_to_id ])` permits only the assignee. Arrays answer 400 and malformed ids are refused. Names and notification params render through ERB escaping, and the `<script>` examples pass for flash, header, timeline, select, list and button labels.
- Performance: the lead list and pipeline preload `assigned_to`, with query-count specs. The notifications list reads copied params and has a query-count spec. The bell count uses the `(recipient_id, read_at, created_at)` index.
- Job: `NotificationJob` has no retries and discards on `ActiveJob::DeserializationError`. Recipients are recomputed at perform time. Rows are created in one transaction, then broadcast. Enqueue failures are reported, and the visitor's enquiry still succeeds.
- Migrations and schema match spec and `docs/database-schema.md` (FKs, cascade on recipient, event check, indexes). The docs changes match the code.
- F-39 and F-40 repairs re-examined against the target code and closed (see ledger).

## Findings

- F-41 [P3] open - The lead page queries and builds its assignment choices in the view (new; consistency only)
- F-39 [P3] closed - repair re-reviewed, no new defect
- F-40 [P3] closed - repair re-reviewed, no new defect
- No P0 or P1 finding is open or fixed. The earlier P3 entries F-19 to F-38 from previous features are unchanged.

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run (network-backed or may fetch data). This delta changes no Gemfile, Gemfile.lock or importmap.
- `bin/ci` was not run as one command; its steps were run individually except the two audits above.
- No single uninterrupted green `bundle exec rspec` in this session: Chrome dropped its session partway through the full run. The system specs were re-run on their own and all 62 passed, and every non-system example passed in the full run.
- This is the first feature to broadcast over Action Cable. The production path (Solid Queue worker, `solid_cable`, wss through the SSL proxy) is not exercised locally, because the specs use the `test` cable adapter.
- Turbo restoration visits (browser Back) show the bell from the cached page snapshot until the next navigation. This is outside the spec and not tested.
- Check was not required and was not run.

## Try it now

Run or do:

1. Start the app with `bin/dev`.
2. In a private window, sign in at http://localhost:3000/login as `staff@example.test` with password `development-only-password`. Open http://localhost:3000/admin/notifications.
3. In a normal window, sign in as `admin@example.test` with the same password. The sign-in code is in http://localhost:3000/letter_opener.
4. Open any lead from http://localhost:3000/admin/leads. If the list is empty, send one enquiry from http://localhost:3000/contact first.
5. Choose "Sam Staff" under "Assigned to" and press Assign.

Expected:

- **Admin window:** the notice "Assigned \<lead name\> to Sam Staff.", "Assigned to Sam Staff" in the lead's header line, and a timeline entry "Assigned to Sam Staff · Avery Admin" with the time.
- **Sam's window, without reloading:** the top-bar bell shows a "1" badge. After a reload, the list shows "Avery Admin assigned you \<lead name\>" with an Unread badge and a "Mark as read" button.

This proves: a manager can assign a lead, the change is recorded on the timeline, and the assignee's bell updates live.
