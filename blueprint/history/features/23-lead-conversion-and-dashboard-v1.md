# Feature: Lead conversion and dashboard v1

**From build-plan:** feature 23
**Build attempt:** 1
**Status:** verified
**Branch:** feature/lead-conversion-and-dashboard-v1

## Goal

Staff who manage leads can convert a Won lead into a client, exactly once.
Conversion creates a client organisation or links an existing one, and adds the lead's contact person to it through the existing invite flow.
It also records the conversion on the lead's timeline and in the audit log, and keeps the stage at Won from then on (P3-15, PRD §6.4).

The admin dashboard replaces its placeholder with a first version (P3-16): personal work queues for new enquiries, qualified leads, pending proposals and follow-ups due, plus recent lead activity.

## In scope

- **Data:** `leads.converted_at`, `converted_by_id` and `client_organization_id`, with a check that a converted lead is Won and has an organisation and a converter. `ClientOrganization has_many :leads`.
- **Rules:**
  - Only a current (not archived), unconverted lead at Won can be converted.
  - A converted lead's stage can't change: Change stage, Mark as lost and pipeline moves are refused.
  - Archiving and restoring a converted lead still work.
- **`Crm::LeadConversion`:** one transaction under the lead's row lock, then the organisation's.
  - **New organisation:** name from the company name, else the contact's name. Country from the lead. The default currency comes from the country (A-03, the model's existing rule).
  - **Existing organisation:** any current (active or inactive) organisation, re-checked under its lock.
  - **Contact:** the lead's contact name and email (editable), role owner by default.
    - Added through `Clients::Invite`, and the invitation or access email is sent only after the conversion commits.
    - If that email is already an active contact of the chosen organisation, they are linked as they are, and no email is sent.
  - **Recorded:** the lead gets `converted_at`, `converted_by` and `client_organization`, a `conversion` timeline entry, and a `lead.converted` audit entry.
  - **Never twice:** a second conversion, from a double click or two tabs, answers `:already_converted` and writes nothing.
- **Conversion UI:**
  - `GET /admin/leads/:lead_id/conversion/new` and `POST /admin/leads/:lead_id/conversion`, authorized by `Admin::LeadPolicy#convert?` (`can_manage_leads`).
  - The lead page offers **Convert to client** on a convertible lead. A converted lead shows "Converted to <organisation> on <date> by <name>" and no stage controls.
  - The timeline shows "Converted to <organisation>".
- **Dashboard v1:** the four counts, each linking to its list, and the latest 10 timeline entries on leads the person can see. These replace the current team and client counts and the "Nothing here yet" panel.
- **Docs:** `docs/database-schema.md`, `docs/architecture.md` §6.2, `docs/authorization.md`.

## Out of scope

- **Projects (feature 24):** creating or linking a project, `leads.project_id`, and copying the accepted proposal's terms. PRD §6.4 "Create or link a project" lands with 24, where the build plan puts it.
- **Proposals:** they stay where they are. A lead's proposals stay on the lead (A-08). Drafting a new proposal from a converted lead stays possible, as today.
- **Organisation page:** listing an organisation's converted leads, or linking from it back to them.
- **Conversion extras:** undoing a conversion, notifications about it, and choosing billing contact or approver flags on the conversion form. An owner already counts as both, and other flags are set on the Contacts tab.
- **Other dashboard metrics:** the rest of PRD §5.1 (projects, invoices, payments, milestones, approvals, workload). They arrive with feature 43 once their data exists. No proposal list filter is added either: the pending count links to the plain proposal list.
- **Portal changes.**

## Build loop

`workflow.stepReview` is `feature` and `workflow.checkpointCommits` is `disabled`.
- Build the steps in order. Run each step's focused specs, and tick a step only when its done-when passes.
- After the last step, run `bin/ci` once and present one review packet.
- No commits during the build. `/complete` makes the work commit.

## Build steps

- [x] **Step 1: Data and the lead rules.**
  - Add the migration `AddConversionToLeads`:
    - `converted_at` (datetime);
    - `add_reference :leads, :converted_by` (uuid, FK to `users`, indexed);
    - `add_reference :leads, :client_organization` (uuid, FK, indexed, not unique, since several leads may convert into one organisation);
    - the check `leads_converted_check`: `converted_at IS NULL OR (stage = 'won' AND client_organization_id IS NOT NULL AND converted_by_id IS NOT NULL)`.
  - Changes to `Lead`:
    - `belongs_to :client_organization, optional: true` and `belongs_to :converted_by, class_name: "User", optional: true`;
    - `converted?` and `convertible?` (Won, not archived, not converted).
  - `Lead#change_stage`, under its existing lock and after the "already at that stage" check: a converted lead adds the base error "A converted lead stays Won." and returns false.
  - `ClientOrganization has_many :leads`.
  - Update the `leads` section of `docs/database-schema.md`: the three columns marked as built in feature 23, the check, the index, and `project_id` left for P4.
  - Done when `spec/models/lead_spec.rb` shows:
    - `convertible?` for each case;
    - `change_stage` refusing a converted lead, including to Lost, with nothing written;
    - the database refusing a converted lead without an organisation, without a converter, or at a stage other than Won.
  - Migrate, roll back and migrate again cleanly.
- [x] **Step 2: Let `Clients::Invite` save without sending.**
  - Split `Clients::Invite#save` into two parts, so a caller can save inside its own transaction and send after its commit:
    - one saves the user, membership and audit rows (no transaction of its own, no email) and returns whether it did;
    - `deliver` sends the email.
  - `save` keeps its exact behaviour (transaction, email after, `RecordNotUnique` handling) on top of them.
  - Done when `spec/services/clients/invite_spec.rb` and the contact request specs pass unchanged, and a new example shows saving without sending enqueues no email.
- [x] **Step 3: `Crm::LeadConversion`.**
  - Build it as an `ActiveModel::Model` form object, as `Clients::Invite` is, so each error sits on its field.
    - Attributes: `organization_choice` (`new` or `existing`, default `new`), `organization_name`, `country`, `client_organization_id`, `contact_name`, `contact_email`, `role` (default `owner`).
    - Built from a lead, the defaults are filled from it.
  - `call(by:)` returns `:converted`, `:already_converted`, `:not_convertible` or `:invalid`, and exposes `organization` and `invited?`. In one transaction:
    1. `lead.lock!`. Answer `:already_converted` when it is converted. Answer `:not_convertible` when it is archived or not at Won.
    2. **New organisation:** build it and validate it, with its errors moved onto `organization_name` and `country`. **Existing organisation:** find it among `ClientOrganization.current`, then `lock!` it and re-check that it isn't archived. Otherwise add an error on `client_organization_id`: "must be chosen" when it is blank, "must be chosen from the list" when it isn't an organisation, and "has been archived" when it is archived, whether before the submit or meanwhile (F-55; the form shows each after the "Organisation" label).
    3. **Contact:** an active membership of that email in the chosen organisation is reused. Otherwise build a `Clients::Invite` with the contact fields, save it without sending, and move its errors onto `contact_name`, `contact_email` and `role`.
    4. Any error rolls back everything and answers `:invalid`.
    5. Save the new organisation. Set `converted_at`, `converted_by` and `client_organization` on the lead.
    6. Add the timeline entry: `lead_activities` kind `conversion`, actor `by`, `occurred_at` now, metadata `client_organization_id`, `client_organization_name`, `organization_created`, `contact_invited`.
    7. Write `AuditLog.record!(action: "lead.converted", actor: by, auditable: lead, client_organization:, metadata: { "client_organization_id", "organization_created", "organization_membership_id", "contact_invited" })`.
  - After the commit, `deliver` the invite when one was saved.
  - `RecordNotUnique` from the contact's account or membership rolls the whole conversion back and answers `:invalid`, with the "has already been taken" error on `contact_email`.
  - Lock order: lead, then organisation. Nothing locks an organisation and then a lead.
  - Done when `spec/services/crm/lead_conversion_spec.rb` shows:
    - a new organisation from the lead's details, with NZD for NZ and USD otherwise, and one owner contact invited after the commit;
    - linking an existing organisation;
    - an existing active contact linked without an email;
    - a staff member's email, or a deactivated contact, refused on `contact_email`, with nothing written;
    - an archived, not-Won, or already converted lead refused, with nothing written;
    - an organisation archived before the submit refused;
    - a failure after the contact is saved rolling back everything, with no email enqueued;
    - a two-thread double conversion making one organisation, one membership and one audit row, the second answering `:already_converted` (a `concurrency:` example, with rows deleted by id).
- [x] **Step 4: Conversion screens and the lead page.**
  - **Routes:** `resource :conversion, only: %i[ new create ]` in the leads module scope. `Admin::LeadPolicy#convert? = user.staff_can?(:manage_leads)`.
  - **`Admin::Leads::ConversionsController`:**
    - It authorizes the class first (403), then loads the lead through `policy_scope` (404).
    - `new` and `create` on a converted or unconvertible lead redirect to the lead with an alert:
      - "This lead was already converted to <organisation>."
      - "Only a Won lead can be converted."
      - "Restore this lead before converting it."
    - `create` redirects with 303:
      - `:converted` goes to the organisation's page, with "Converted <contact name> into <organisation>." plus " Invitation sent to <email>." or " <name> is already a contact.";
      - `:invalid` re-renders the form with 422.
  - **Form** (`app/views/admin/leads/conversions/new.html.erb`):
    - Breadcrumbs: Leads, the lead's name, then Convert to client.
    - A "Client organisation" fieldset with radio buttons:
      - **New organisation**, with Name and Country (the same country select as the organisation form);
      - **Existing organisation**, with a select of current organisations by name.
    - A "Contact" fieldset with Name, Email and Role (Owner or Collaborator). Its hint reads "We'll email them an invitation to the client portal, unless they're already a contact of this organisation."
    - "Convert to client" and a Cancel link back to the lead.
    - Errors use `components/error_summary`, and fields use `components/field`, matching the other admin forms.
  - **Lead page:**
    - **Convert to client** is a link button shown when `convert?` and `convertible?`.
    - A converted lead shows "Converted to <organisation> on <date> by <name>". The organisation links to its page for people allowed to open it, and is plain text otherwise.
    - A converted lead has no Change stage form. Archive and Restore stay.
  - **`LeadActivitiesHelper`:** `conversion` shows "Converted to <name>" with an existing icon.
  - **`docs/authorization.md` §3.1:** the Lead conversion row gains its routes and `convert?`.
  - Done when the new `spec/requests/admin/leads/conversions_spec.rb` and the extended `spec/requests/admin/leads_spec.rb` show:
    - a manager converting a lead and landing on the organisation with the notice;
    - the 422 with field errors;
    - the 403 for staff without `can_manage_leads` and for client users;
    - the 404 for a lead outside the scope;
    - the redirects for converted, not-Won and archived leads;
    - the lead page's button, conversion line and missing stage form;
    - the stage update request refused for a converted lead.
- [x] **Step 5: Dashboard v1.**
  - In `Admin::DashboardsController#show`, with `leads = policy_scope([ :admin, Lead ])`:
    - **New enquiries:** `leads.current.stage_new.count`, linking to `admin_leads_path(stage: "new")`.
    - **Qualified leads:** `leads.current.stage_qualified.count`, linking to `admin_leads_path(stage: "qualified")`.
    - **Pending proposals:** only when `policy([ :admin, Proposal ]).index?`. Proposals in the scope with status `sent` or `viewed`, linking to `admin_proposals_path`.
    - **Follow-ups due:** the signed-in person's pending follow-ups due by the end of today in the app's time zone (`Time.current.end_of_day`), overdue included. Check which follow-ups the My follow-ups page lists (for example, archived leads) and count the same ones. Links to `admin_follow_ups_path`.
    - **Recent activity:** the 10 newest `LeadActivity` rows on `leads` (archived included), preloading actor and lead. They are shown with the existing timeline component, each linking its lead by name, or with an empty state "No lead activity yet".
  - The view keeps the greeting header. Each count tile is a link whose name is its label and count.
  - Remove the team, organisation, client user and invitation counts and the "Nothing here yet" panel.
  - Done when `spec/requests/admin/dashboards_spec.rb` (updated) shows:
    - counts scoped for a manager and for assigned-only staff;
    - no proposals tile for staff without `can_manage_leads`;
    - follow-ups due including overdue and excluding tomorrow's, completed ones and other people's;
    - recent activity limited to 10 and to visible leads, newest first;
    - the empty state;
    - escaped names.
- [x] **Step 6: System spec and docs.**
  - `spec/system/lead_conversion_spec.rb`:
    1. A lead manager opens a Won lead, clicks **Convert to client** and submits with a blank organisation name. The error is shown.
    2. They fix it and submit. They land on the new organisation with the notice, and its Contacts tab lists the contact as invited.
    3. Back on the lead, the conversion line shows and Change stage is gone.
    4. The dashboard's recent activity shows "Converted to <organisation>".
    - Run `expect_wcag_clean` on every page state shown.
  - `docs/architecture.md` §6.2: describe the built conversion and move the project steps to feature 24.
  - Done when the system spec passes with axe clean and the docs match the code.
- [x] **Step 7: Fix review findings F-54 and F-55.**
  - **F-54:** a converted lead's pipeline card has no stage form and can't be dragged; it reads "Converted to a client" instead. `components/_kanban_card` takes `draggable:` (default true). The server refusal stays.
  - **F-55:** `Crm::LeadConversion` looks the chosen organisation up by id, then gives the step 3.2 error for a blank choice, an id that isn't an organisation, and an archived organisation, before the submit or under the lock.
  - Done when `spec/requests/admin/leads/pipelines_spec.rb` shows a converted card without a stage form or drag, the service and request specs assert each message, the focused specs and RuboCop pass, and F-54 and F-55 are marked `fixed`.
- [x] **Step 8: Fix review findings F-56 and F-57.**
  - **F-56:** a request example signed in as assigned-only staff (`world.staff_sam`) shows a Won lead assigned to them without **Convert to client**, and a converted lead assigned to them naming its organisation as plain text. It replaces the example that stubbed `Admin::ClientOrganizationPolicy#show?`.
  - **F-57:** `Crm::LeadConversion` locks an existing organisation `FOR SHARE`, not `FOR UPDATE`. An archive's update still waits for it, so the archived re-check holds, but the foreign-key share locks that adding a contact takes no longer wait on it. The Contacts tab (user row, then organisation) and a conversion (organisation, then user row) adding the same person at once then can't deadlock.
  - **F-57, found while testing it:** `Clients::Invite` checked for an existing membership before its validation locked the person's user row, so a request that waited behind another adding the same person passed its checks, then raised `ActiveRecord::RecordInvalid` on save (a 500). It now locks an existing account's row before its checks, so the second request answers with the form error "belongs to an existing contact of this client". This holds for two Contacts-tab invites as well as for an invite and a conversion.
  - Done when a two-connection example in `spec/services/crm/lead_conversion_spec.rb` runs a Contacts-tab invite and a conversion of the same person into the same organisation at once: the invite saves, the conversion answers `:invalid` with the existing-contact error and without converting, no deadlock is raised, and the example fails with the old `FOR UPDATE` lock. A two-connection example in `spec/services/clients/invite_spec.rb` has two invites of the same person at once: the first saves and the second returns false with that error, and it fails without the new lock. The focused specs and RuboCop pass, and F-56 and F-57 are marked `fixed`.
- [x] **Step 9: Fix review finding F-58.**
  - When the choice is New organisation but an organisation is also picked from the Existing list, `Crm::LeadConversion` adds an error on `client_organization_id`, "must be left blank to create a new organisation. To link this one, choose Existing organisation", and answers `:invalid`, writing and sending nothing. A conversion that can't be undone never silently ignores a pick.
  - Done when the service spec and `spec/requests/admin/leads/conversions_spec.rb` show that case answering `:invalid` / 422 with the error on the Organisation field and nothing converted or emailed, the focused specs and RuboCop pass, and F-58 is marked `fixed`.
- [x] **Step 10: Fix review finding F-59 and the activity timeline's width.**
  - **F-59:** the conversion form's Organisation select always offers the blank "Choose an organisation" option (`include_blank:` instead of `prompt:`, which Rails drops once a value is present). After the F-58 error the pick stays selected and can be cleared. After "has been archived" or "must be chosen from the list", no organisation is selected, so the browser can't fall back to the first one. The form's comment says a pick must be cleared to create a new organisation.
  - **Timeline width, found by the screenshot check:** the shared timeline component combined two daisyUI modifiers. daisyUI allows one, and its vertical `timeline-snap-icon` rule set the start column back to `minmax(0, 1fr)` after `timeline-compact` had set it to 0. So every entry started halfway across its panel, on the dashboard's Recent activity and on the lead page. The component keeps `timeline-compact` and snaps the icon to the top with the row variable that `timeline-snap-icon` set, as a utility on each item.
  - Done when `spec/requests/admin/leads/conversions_spec.rb` shows the blank option after the F-58 error (with the pick still selected) and after the archived error (with no organisation selected), and fails with `prompt:` restored. `spec/system/lead_conversion_spec.rb` shows the dashboard's newest Recent activity entry starting next to its icon at the list's left edge, with the icon at the entry's top, and fails with the old classes. Screenshots of the dashboard and lead page show full-width entries. The focused specs and RuboCop pass, F-59 is marked `fixed`, and `docs/design-system.md` names the new classes.

## Files / areas

- `db/migrate/<timestamp>_add_conversion_to_leads.rb`, `db/schema.rb`
- `app/models/lead.rb`, `app/models/client_organization.rb`
- `app/services/clients/invite.rb`, `app/services/crm/lead_conversion.rb` (new)
- `app/policies/admin/lead_policy.rb`, `config/routes.rb`
- `app/controllers/admin/leads/conversions_controller.rb` (new), `app/views/admin/leads/conversions/new.html.erb` (new), `app/views/admin/leads/show.html.erb`
- `app/helpers/lead_activities_helper.rb`
- `app/controllers/admin/dashboards_controller.rb`, `app/views/admin/dashboards/show.html.erb`
- `app/views/components/_timeline.html.erb`, `docs/design-system.md` (Step 10)
- Specs:
  - `spec/models/lead_spec.rb`
  - `spec/services/clients/invite_spec.rb`, `spec/services/crm/lead_conversion_spec.rb` (new)
  - `spec/requests/admin/leads/conversions_spec.rb` (new), `spec/requests/admin/leads_spec.rb`, `spec/requests/admin/dashboards_spec.rb`
  - `spec/policies/admin/lead_policy_spec.rb`
  - `spec/system/lead_conversion_spec.rb` (new)
  - factories as needed
- `docs/database-schema.md`, `docs/architecture.md`, `docs/authorization.md`

## Data / contracts

- **`leads`:**
  - `converted_at` timestamptz, null until converted.
  - `converted_by_id` uuid FK `users`.
  - `client_organization_id` uuid FK `client_organizations`, indexed, not unique.
  - `leads_converted_check` as in Step 1.
  - The conversion fields are set only by `Crm::LeadConversion` and never cleared.
- **`lead_activities`:** kind `conversion`, `body` null, metadata `{ "client_organization_id", "client_organization_name", "organization_created" => bool, "contact_invited" => bool }`.
- **Audit:** `lead.converted` (in the Commercial list of `docs/authorization.md`). The actor is the staff member, the auditable is the lead, and `client_organization` is the organisation. Metadata holds ids and booleans only. `Clients::Invite` still writes its own `organization_membership.changed` and `user.invited` entries.
- **Service results:** `:converted`, `:already_converted`, `:not_convertible`, `:invalid`, with the errors on the form object.
- **Text:** organisation and contact names render only as escaped text, in flashes, the lead page, the timeline and the dashboard.
- **Dashboard:** it shows counts only, no money, so no per-currency totals are needed in v1.

## Testing

- **Baseline:** `bin/ci` on main `3727329` passed: 2035 examples, 0 failures (2 min 40 s).
- **Per step:** each step runs its focused specs, then `bin/rubocop` on the changed files.
- **Final gate:** `bin/ci` runs once after Step 6.
- **Concurrency example:** it follows `spec/support/concurrency.rb`. It lists every table it commits to, and deletes its rows by id, children first, before truncation.
- **Accessibility:** the system spec runs `expect_wcag_clean` on every page state it shows.

## Notes for the AI

- **Proportionality:** reuse `Clients::Invite`, `ClientOrganization`'s country-to-currency rule, `Lead#change_stage` and the existing components. No new gems and no new configuration.
- **Concurrency:** the lead's row lock plus the `converted_at` check is the duplicate guard, backed by the check constraint. `Lead#change_stage` also locks the lead, so a stage change and a conversion serialize.
- **No rolled-back email:** never enqueue the invitation inside the transaction, and test that a rolled-back conversion enqueues nothing.
- **Authorization:** all of it goes through the policies. Assigned-only staff can see a converted lead's page but not convert. The organisation link on the lead page follows `Admin::ClientOrganizationPolicy#show?`.
- **Feature 24:** keep `Crm::LeadConversion` free of project code. Feature 24 extends it.

## Decisions

Owner answers, 2026-12-18:

1. **When:** only a current Won lead can be converted, and afterwards its stage stays Won.
2. **Contact:** the lead's contact is always added as a contact of the organisation through the invite flow (owner by default), so they get the portal invitation or access email after the commit. An existing active contact of the chosen organisation is linked without an email.
3. **Organisation:** conversion either creates a new organisation from the lead or links an existing current one.
4. **Dashboard:** personal work queues. New enquiries are current leads at New, qualified leads are current leads at Qualified, and pending proposals are sent or viewed (lead managers only). Follow-ups due are the person's own, due by the end of today, overdue included. Recent activity is the latest 10 entries on visible leads. These replace the current counts and the placeholder.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":24335,"specSha256":"9c682d826b868922661a06a6b3433f2a5c453cdb67f356667efb5ba5683604d1","branch":"refs/heads/feature/lead-conversion-and-dashboard-v1","head":"fe33195f031a13b1c2e90f8259e4689c39320993","baseRef":"refs/heads/main","baseCommit":"37273298f26b71540df6443ec3a513c754b057a6","sourceTree":"a03f9161eb6025464e47c4120c636cab999ce59c","landing":"local-merge","absentOptional":[]} -->

## Findings

### 23/F-54 [P3] closed - The pipeline still offers Move and drag for a converted lead, and every attempt is refused

**File:** app/views/admin/leads/pipelines/_card.html.erb:19, app/views/components/_kanban_card.html.erb:4, app/controllers/admin/leads/pipelines_controller.rb:9
**Found:** 2026-12-18 by /audit independent (scope: current; lens: quality)
**Why it matters:** A converted lead stays Won and current, so it stays in the pipeline's Won column. The lead page hides its stage form (`app/views/admin/leads/show.html.erb`, `unless @lead.converted?`), but the pipeline card still renders the Stage select and Move button for every lead, and the card is still `draggable="true"`. Choosing a stage, or dropping the card on another column, always comes back with "A converted lead stays Won." (`Admin::Leads::StagesController#update`; `spec/requests/admin/leads/stages_spec.rb` covers the refusal). The server rule holds, but the board offers a control that can never succeed on a lead that sits there for good. More of these build up in the Won column with every conversion.
**Suggested fix:** In `pipelines/_card.html.erb`, skip the stage form for `lead.converted?` and show a short "Converted" line in its place. In `components/_kanban_card`, add a `draggable:` local (default true) so the card can turn off dragging. Add a request spec that a converted lead's card has no stage form. The server refusal stays. No current requirement is lost.
**Resolution:** Fixed in Step 7 (2026-12-18). `pipelines/_card.html.erb` renders a converted lead's card with `draggable: false` and "Converted to a client" in place of the stage form; `components/_kanban_card` takes `draggable:` (default true). The server refusal stays. `spec/requests/admin/leads/pipelines_spec.rb` checks the card has no form, select, button, `draggable`, kanban target or drag action; the pipeline system spec still passes.
Closed by independent review on 2026-12-18 (target `1d50a569fc741adda40f41b635b189dfb30ee34c`). `_card.html.erb:5` passes `draggable: !lead.converted?`, and `_card.html.erb:20` swaps the stage form for "Converted to a client". `components/_kanban_card.html.erb:4-6` drops `draggable`, `cursor-grab`, the `card` target and the drag actions when `draggable` is false, so `kanban#start` never runs for that card and `drop` returns early with no `dragged` card. `spec/requests/admin/leads/pipelines_spec.rb:67` asserts each of these, `spec/requests/admin/leads/stages_spec.rb:96` keeps the server refusal, and `spec/system/lead_pipeline_spec.rb` passes. No new defect found in the repair.

### 23/F-55 [P3] closed - The existing-organisation errors don't use the spec's wording

**File:** app/services/crm/lead_conversion.rb:85-93
**Found:** 2026-12-18 by /audit independent (scope: current; lens: quality)
**Why it matters:** Step 3.2 of the spec asks for an error on `client_organization_id` that reads "Choose an organisation" when it is blank, and "has been archived" when it was archived meanwhile. The code adds "must be chosen from the list" for a blank choice, an unknown id, and an organisation archived any time before the submit's `find_by`. "has been archived" appears only when the archive commits in the short gap between `ClientOrganization.current.find_by` and `existing.lock!`. So the common case, someone archiving the organisation while the form is open, shows the generic message, not the one the spec names. `spec/services/crm/lead_conversion_spec.rb:129` and `spec/requests/admin/leads/conversions_spec.rb:109` assert the implemented wording, so the suite encodes the drift. The behaviour is otherwise correct: nothing is written and the form comes back with 422.
**Suggested fix:** Either update the spec's step 3.2 to the implemented wording, or change the service. For the service: add "Choose an organisation" when `client_organization_id` is blank. When an id is given, look it up with `ClientOrganization.find_by(id:)`. Add "has been archived" when the record exists but is archived, and "must be chosen from the list" when it doesn't exist. Keep the lock-and-recheck. Update the two spec assertions to match. No current requirement is lost.
**Resolution:** Fixed in Step 7 (2026-12-18). `Crm::LeadConversion` now says "must be chosen" for a blank choice, "must be chosen from the list" for an id that isn't an organisation, and "has been archived" for an archived one, whether archived before the submit (found by id) or meanwhile (re-checked under the lock). The builder prefixes the "Organisation" label, so spec step 3.2 now names these messages instead of "Choose an organisation". The service spec asserts each case; the request spec covers the blank and archived messages on the field.
Closed by independent review on 2026-12-18 (target `1d50a569fc741adda40f41b635b189dfb30ee34c`). `Crm::LeadConversion#locked_or_new_organization` gives "must be chosen" for a blank id, "must be chosen from the list" when `ClientOrganization.find_by(id:)` finds nothing (a malformed id casts to nil, so it answers this rather than raising), and "has been archived" after `existing.lock!` reloads an archived record. That covers an organisation archived before the submit and one archived meanwhile. This matches the committed spec step 3.2. `spec/services/crm/lead_conversion_spec.rb:124` asserts nil, blank, unknown uuid, malformed id and archived, each with nothing written, and `:140` covers an archive committed during the lock. `spec/requests/admin/leads/conversions_spec.rb:104` and `:112` show the blank and archived messages on the field with 422. No new defect found in the repair.

### 23/F-56 [P3] closed - No spec shows assigned-only staff the lead page's conversion gates

**File:** app/views/admin/leads/show.html.erb:25, app/views/admin/leads/show.html.erb:43, spec/requests/admin/leads_spec.rb:688-723
**Found:** 2026-12-18 by /audit independent (scope: current; lens: tests)
**Why it matters:** The spec's Notes say assigned-only staff can open a converted lead's page but can't convert it, and that the organisation link follows `Admin::ClientOrganizationPolicy#show?`. The view applies both rules: `policy([ :admin, Lead ]).convert?` guards the Convert to client button, and `policy([ :admin, ClientOrganization ]).show?` guards the organisation link. But the new lead-page examples run only as `admin` and `staff_leads`, and both checks pass for them. The no-link example stubs `show?` with `allow_any_instance_of`. The `refusals` examples for `staff_alex`, `staff_sam` and the others use leads at New, which can never be converted. So no spec fails if the `convert?` guard is removed or the organisation check uses the wrong predicate. Assigned-only staff would then see a Convert button and an organisation link, and both answer 403. A scratch request probe outside the repo checked today's behaviour, and it is right. Signed in as `staff_sam`, a Won lead assigned to them has no Convert button and keeps its stage form. A converted lead assigned to them names its organisation as plain text and has no stage form.
**Suggested fix:** In the `refusals` group of `spec/requests/admin/leads_spec.rb`, add an example as `world.staff_sam` with a Won lead and a converted lead, both assigned to them. Assert there is no "Convert to client" link and the converted lead names its organisation without a link to `admin_client_organization_path`. The stubbed example can then use this real user. No current requirement is lost.
**Resolution:** Fixed in Step 8 (2026-12-19). The `refusals` group of `spec/requests/admin/leads_spec.rb` signs in as `world.staff_sam` with a Won lead and a converted lead, both assigned to them: no Convert to client link and the stage form kept on the first; the organisation named without a link to `admin_client_organization_path` and no stage form on the second. The example that stubbed `Admin::ClientOrganizationPolicy#show?` is removed.
Closed by independent review on 2026-12-19 (fresh subagent, target `55a8f50fbe3929ce63c64c08e68ad73f1e375691`). `spec/requests/admin/leads_spec.rb:803` signs in as the real `world.staff_sam` (no `can_manage_leads`), with no stubs. On a Won lead assigned to them it asserts no "Convert to client" link, no link to `new_admin_lead_conversion_path` and the stage form kept. On a converted lead assigned to them it asserts the organisation's name, no link to `admin_client_organization_path` and no stage form. The stubbed example is gone (no `allow_any_instance_of(Admin::ClientOrganizationPolicy)` left in `spec/`). Two scratch mutations, loaded only into the test process, each made the example fail: `Admin::LeadPolicy#convert?` forced to true (the Convert link appears), and `Admin::ClientOrganizationPolicy#show?` forced to true (the organisation link appears). The view guards (`app/views/admin/leads/show.html.erb:25` and `:43`) are unchanged and correct. No new defect found in the repair.

### 23/F-57 [P3] closed - Converting into an existing organisation can deadlock with the Contacts tab adding the same person

**File:** app/services/crm/lead_conversion.rb:96, app/models/organization_membership.rb:53, app/services/clients/invite.rb:27-35
**Found:** 2026-12-18 by /audit independent (scope: current; lens: performance)
**Why it matters:** The conversion locks the chosen existing organisation `FOR UPDATE` (`existing.lock!`). For a contact with an existing account, `Clients::Invite#save_without_sending` then validates the membership, and `OrganizationMembership#user_is_not_staff` locks that user's row `FOR UPDATE`. So the order is organisation, then user. The Contacts tab's `Clients::Invite#save` uses the opposite order inside its transaction. Its validation, and `save!` running it again, lock the user first. Then it inserts the membership and audit rows, and their foreign keys take `FOR KEY SHARE` on the organisation row, which `FOR UPDATE` blocks. If staff add the same existing person to the same organisation from both screens at once, each transaction can end up waiting for the other. PostgreSQL then aborts one with a deadlock error. Neither path rescues `ActiveRecord::Deadlocked`, so that request ends in a 500. Both transactions roll back cleanly, so nothing is half-written, no email is sent, and a retry succeeds. The spec's lock-order note covers the lead and the organisation, not this user row. This is not reproduced. Confirming it needs a two-connection probe that holds the Contacts-tab transaction between its user lock and its membership insert.
**Suggested fix:** Lock the existing organisation with `existing.lock!("FOR SHARE")`. An archive's `UPDATE` still waits for that lock, so the archived re-check keeps working, but foreign-key inserts no longer conflict with it. Alternatively, rescue `ActiveRecord::Deadlocked` in `Crm::LeadConversion#call` next to `RecordNotUnique` and show the form again. Add a two-thread example to `spec/services/crm/lead_conversion_spec.rb` either way. No current requirement is lost.
**Resolution:** Fixed in Step 8 (2026-12-19), and reproduced first: with the old update lock, the new two-connection example in `spec/services/crm/lead_conversion_spec.rb` ends in `PG::TRDeadlockDetected`. `Crm::LeadConversion` now locks an existing organisation `FOR SHARE`, which an archive still waits for but foreign-key share locks don't. Testing it showed a second gap: `Clients::Invite` checked for an existing membership before its validation locked the user row, so the request that waited raised `ActiveRecord::RecordInvalid` on save. It now locks an existing account's row before its checks and answers 'belongs to an existing contact of this client'. The conversion example (invite saves, conversion `:invalid` with that error) and a two-invites example in `spec/services/clients/invite_spec.rb` each fail when either change is undone (deadlock, or `RecordInvalid`). `docs/architecture.md` §6.2 describes both locks.
Closed by independent review on 2026-12-19 (fresh subagent, target `55a8f50fbe3929ce63c64c08e68ad73f1e375691`). `Crm::LeadConversion#locked_or_new_organization` takes `existing.lock!("FOR SHARE")` (`app/services/crm/lead_conversion.rb:100`). An archive's `UPDATE` (FOR NO KEY UPDATE) still conflicts with it, so the archived re-check holds. The `FOR KEY SHARE` locks that the membership, audit and lead foreign keys take don't conflict with it, and PostgreSQL grants them without queueing. `Clients::Invite#records_valid?` now locks an existing account's row (`app/services/clients/invite.rb:76`) before `existing_account_refusal`, inside the transaction of `save` or of the conversion. The resulting order is lead, then organisation (share), then user for a conversion, and user, then organisation (key share) for the Contacts tab. No path locks a user row and then waits for an update lock on an organisation or lead, so there is no cycle. The Contacts tab took the user lock first before this change too, through `OrganizationMembership#user_is_not_staff`, so its lock order is unchanged. Scratch mutations, loaded only into the test process, confirmed both examples. With `FOR UPDATE` restored, `spec/services/crm/lead_conversion_spec.rb:255` fails with `ActiveRecord::Deadlocked` ("while locking tuple ... in relation users"). With the new user lock removed, both it and `spec/services/clients/invite_spec.rb:230` fail with `ActiveRecord::RecordInvalid` ("Client organization has already been taken"). Unmutated, both service spec files passed three runs in a row, and the test database was empty after each. No new defect found in the repair.

### 23/F-58 [P3] closed - An organisation picked from the Existing list is silently ignored while the radio stays on New organisation

**File:** app/views/admin/leads/conversions/new.html.erb:24 (also app/views/admin/leads/conversions/new.html.erb:41-46, app/services/crm/lead_conversion.rb:83)
**Found:** 2026-12-19 by /audit independent (scope: current; lens: quality)
**Why it matters:** The conversion form always shows both choices. "New organisation" is checked by default, and its Name and Country are already filled from the lead, so they are valid. The "Organisation" select under "Existing organisation" is always enabled, and no script checks its radio when someone picks from it. `locked_or_new_organization` returns `new_organization` whenever `organization_choice` is "new", without looking at `client_organization_id`. So staff who pick an existing client from the list but don't also switch the radio get a new organisation instead, with no warning. The lead is linked to it for good, since a conversion can't be undone and the conversion fields are never cleared. The contact is also emailed an invitation to that new organisation. A scratch request probe (outside the repo, rolled back) posted `organization_choice: "new"` with `client_organization_id` set to Acme Ltd. The response was 303 with "Converted Aroha Ngata into Harbour Clinics. Invitation sent to aroha@harbour.test.": a new organisation, one invitation email enqueued, and the lead not linked to Acme. The flash does name the new organisation, but by then everything is committed. The spec asks for the radio buttons, but it doesn't decide this case.
**Suggested fix:** The smallest server-side guard: in `Crm::LeadConversion#locked_or_new_organization`, when `organization_choice` is "new" and `client_organization_id` is present, add an error on `client_organization_id` such as "is chosen, so choose Existing organisation or clear the list", and answer `:invalid`. Add a service and a request example. Optionally, a small Stimulus action could also check the Existing radio when the select changes. No current requirement is lost.
**Resolution:** Fixed in Step 9 (2026-12-19). `Crm::LeadConversion#locked_or_new_organization` now creates a new organisation only when no organisation is picked; with New organisation chosen and a pick from the list, it adds `PICKED_WITH_NEW` on `client_organization_id` ('Organisation must be left blank to create a new organisation. To link this one, choose Existing organisation') and answers `:invalid`, writing and sending nothing. The service spec and `spec/requests/admin/leads/conversions_spec.rb` (422, the radio still on New, the pick kept selected, the error on the field, no mail) both fail when the guard is removed. No Stimulus change: the server guard covers every client.
Re-examined 2026-12-19 by /audit independent (fresh subagent, target `adb60cd729d2159222d8ba0231d5c9fe1bcdd971`): left `fixed`, not closed. The guard itself holds. `Crm::LeadConversion#locked_or_new_organization` (`app/services/crm/lead_conversion.rb:84-91`) builds a new organisation only when `client_organization_id` is blank, and otherwise adds `PICKED_WITH_NEW` on `client_organization_id` and returns nil, so `call` answers `:invalid` before anything is saved or enqueued. A scratch mutation, loaded only into the test process, restored the old `return new_organization if organization_choice == "new"`, and both `spec/services/crm/lead_conversion_spec.rb:124` and `spec/requests/admin/leads/conversions_spec.rb:104` then failed. Unmutated, both pass. But the repair introduced a new defect, recorded as F-59: the error says the organisation "must be left blank", yet the form it re-renders has no blank option to choose, because the select's `prompt:` is dropped once a value is present. The skill's close rule requires that a repair introduce no new defect, so F-58 stays `fixed` until F-59's repair is reviewed.
Closed by independent review on 2026-12-19 (fresh subagent, target `fe33195f031a13b1c2e90f8259e4689c39320993`). The guard is unchanged and holds: `Crm::LeadConversion#locked_or_new_organization` (`app/services/crm/lead_conversion.rb:84-91`) builds a new organisation only when `client_organization_id` is blank, and otherwise adds `PICKED_WITH_NEW` and returns nil, so `call` answers `:invalid` before anything is saved or enqueued. A scratch mutation, loaded only into the test process, restored `return new_organization if organization_choice == "new"`, and exactly `spec/services/crm/lead_conversion_spec.rb:124` and `spec/requests/admin/leads/conversions_spec.rb:104` failed (40 examples, 2 failures); unmutated, both pass. The defect this repair introduced (F-59, no blank option to clear the pick) is repaired and closed below. A scratch browser probe (outside the repo, headless Chrome) followed the error's advice end to end: it picked Acme Ltd with New organisation chosen, got the error with Acme Ltd still selected, chose "Choose an organisation" and resubmitted. The lead was converted into a new "Harbour Clinics", and the contact got no Acme Ltd membership. No new defect found.

### 23/F-59 [P2] closed - After a refused organisation choice, the conversion form can't be set back to no organisation

**File:** app/views/admin/leads/conversions/new.html.erb:45-46 (also app/services/crm/lead_conversion.rb:20, app/views/admin/leads/conversions/new.html.erb:4)
**Found:** 2026-12-19 by /audit independent (scope: current; lens: quality)
**Why it matters:** The "Organisation" select uses `prompt: "Choose an organisation"`. Rails renders a `prompt` option only while the field's value is blank, so once a form comes back with an organisation id, the select has no blank option. The F-58 repair depends on that blank option. With New organisation chosen and an organisation picked, the service answers 422 with "Organisation must be left blank to create a new organisation. To link this one, choose Existing organisation". A scratch request probe (outside the repo, rolled back) showed the re-rendered select has only the organisation options, with Acme Ltd selected and no option whose value is `""`. Staff who meant to create a new organisation can't do what the error asks. Every submit with New is refused again, and their only way out is to link the organisation they picked by mistake or to leave the page and lose their edits. The same probe showed a related trap after "Organisation has been archived" (or "must be chosen from the list"). The submitted id isn't among the options, so nothing is marked selected and there is no blank option. A browser then shows, and submits, the first organisation in the list (Acme Ltd). A resubmit without looking at the select would permanently convert the lead into an organisation nobody chose, and invite the contact, as an owner by default, to that client's portal. The error is shown on the field, so this needs a second mistake, but neither the conversion nor the link can be undone. The view comment "the radio button decides which one is used" is also no longer true since F-58.
**Suggested fix:** Replace `{ prompt: "Choose an organisation" }` with `{ include_blank: "Choose an organisation" }`, so the blank option is always rendered. A kept pick stays selected, and an archived or unknown id leaves the blank option showing. Extend `spec/requests/admin/leads/conversions_spec.rb:104` and `:125` to expect an `option[value='']` in `#conversion_client_organization_id`, and the archived case to expect no selected organisation option. Reword the view comment to say a pick from the list must be cleared to create a new organisation. No current requirement is lost.
**Resolution:** Fixed in Step 10 (2026-12-19). The Organisation select in `app/views/admin/leads/conversions/new.html.erb` uses `include_blank: "Choose an organisation"` instead of `prompt:`, so the blank option is always rendered. A kept pick stays selected and can be cleared; an archived or unknown id leaves nothing selected, so the browser shows the blank option, not the first organisation. The form's comment now says a pick must be cleared to create a new organisation. `spec/requests/admin/leads/conversions_spec.rb:104` and `:127` expect the blank option, and the archived case no selected option; both fail with `prompt:` restored. A scratch browser run (outside the repo, throwaway database) cleared the pick after the F-58 error and got "Organisation must be chosen", and after "Organisation has been archived" the select showed "Choose an organisation" (value `""`).
Closed by independent review on 2026-12-19 (fresh subagent, target `fe33195f031a13b1c2e90f8259e4689c39320993`). The Organisation select (`app/views/admin/leads/conversions/new.html.erb:48-49`) passes `include_blank: "Choose an organisation"`, so the blank option is rendered whatever the value. `spec/requests/admin/leads/conversions_spec.rb:112` and `:116` expect the refused pick still selected and the blank option present after the F-58 error. `:136-137` expect the blank option and no selected option after "has been archived". An unknown id takes the same view path, since it matches no option. With `prompt:` restored by a scratch view mutation (a copy of the template on a view path prepended only in the test process), exactly `:104` and `:127` failed (20 examples, 2 failures); unmutated, all pass. A scratch browser probe (outside the repo, headless Chrome) confirmed both paths. After the F-58 error, the pick could be cleared and the conversion created a new organisation. When the picked organisation was archived while the form was open, the error page's select had the value `""` ("Choose an organisation"). A resubmit then answered "Organisation must be chosen" and converted nothing. The view comment (lines 4-5) now says a pick must be cleared to create a new organisation. No new defect found: on first load the blank option is selected, as the prompt was, and a valid kept pick stays selected.

## Independent review

**Status:** passed
**Target commit:** fe33195f031a13b1c2e90f8259e4689c39320993
**Base commit:** 37273298f26b71540df6443ec3a513c754b057a6
**Base ref:** main
**Spec hash:** 9c682d826b868922661a06a6b3433f2a5c453cdb67f356667efb5ba5683604d1
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-19T03:46:32Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-19T03:56:11Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 -uall`, `git ls-files --stage blueprint/context/current-feature.md`: pass, checked before the review and again before this receipt. HEAD, the merge base and the spec hash match the request. Only `blueprint/context/review.md` and `blueprint/context/findings.md` differ. The spec is tracked, so no snapshot applies.
- `bundle exec rspec`: pass (2111 examples, 0 failures, system specs included, 2 min 15 s)
- `bin/rubocop`: pass (412 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- `RAILS_ENV=test bin/rails runner <scratch row-count script outside the repo>`: pass (`{}` before the review and after every run below)
- `bundle exec rspec -r <scratch view mutation outside the repo: the Organisation select back on prompt:> spec/requests/admin/leads/conversions_spec.rb`: failed as expected (20 examples, 2 failures: `:104` and `:127`, both on the missing blank option)
- `bundle exec rspec -r <scratch view mutation outside the repo: the old timeline-snap-icon classes> spec/system/lead_conversion_spec.rb`: failed as expected (the entry started 505 px from the list's left edge, against a limit of 48)
- `bundle exec rspec -r <scratch view mutation outside the repo: only the row variable removed> spec/system/lead_conversion_spec.rb`: failed as expected (the icon sat 10 px below the entry's top, against a limit of 8)
- `bundle exec rspec -r <scratch mutation outside the repo: the F-58 guard removed> spec/services/crm/lead_conversion_spec.rb spec/requests/admin/leads/conversions_spec.rb`: failed as expected (40 examples, 2 failures: service `:124` and request `:104`)
- `bundle exec rspec <scratch system probe outside the repo>`: pass (3 examples, headless Chrome with axe on the F-58 error page). It covered clearing a refused pick and converting into a new organisation, an organisation archived while the form was open, and the timeline's geometry on the lead page and the dashboard.
- `bundle exec rspec spec/services/crm/lead_conversion_spec.rb spec/services/clients/invite_spec.rb spec/requests/admin/leads/conversions_spec.rb spec/requests/admin/dashboards_spec.rb spec/system/lead_conversion_spec.rb`, twice more: pass (76 examples, 0 failures each time; the concurrency examples are stable)
- `RAILS_ENV=test bin/rails runner <scratch migration probe outside the repo>`: pass. Inside one rolled-back transaction, `down` removed the three columns, both foreign keys, both indexes and `leads_converted_check`, and `up` restored them. `schema_migrations` was not changed.
- `bin/bundler-audit`, `bin/importmap audit`: unavailable (not run: they consult advisory data that may need the network, and the delta changes no Gemfile, Gemfile.lock or importmap)
- `bin/ci`: unavailable as one command (excluded by the review brief; it also runs setup and the two audits above). Its RuboCop, Brakeman and RSpec steps ran separately above.
- `/check`: not run (not required by the request)

## Evidence

- Reviewed all 38 changed paths in `3727329..fe33195` against the verified spec:
  - the migration and schema, `Lead`, `ClientOrganization`, `Clients::Invite` and `Crm::LeadConversion`;
  - `Admin::LeadPolicy#convert?`, the route, `Admin::Leads::ConversionsController`, and the stage and loss controllers' converted-lead refusals;
  - `Admin::DashboardsController` and its view, the lead page, the conversion form, the pipeline card, `components/_kanban_card` and `components/_timeline`, `LeadActivitiesHelper` and the dashboard CSS;
  - the four docs, the factory, and the model, policy, helper, service, request and system specs.
- I also followed callers and contracts in `OrganizationMembership#user_is_not_staff`, `User#deactivate!`, the Contacts tab controller, `Crm::ProposalIssuance` (it moves only leads at early stages, so a converted Won lead is never moved), `Admin::ClientOrganizationPolicy` (lead managers already manage organisations, so linking one widens no access), `Admin::FollowUpPolicy::Scope`, `Admin::FollowUpsController#index`, `Admin::ProposalPolicy`, `Admin::LeadPage` and `spec/support/concurrency.rb`.
- Data integrity:
  - The conversion takes the lead's row lock, then re-reads it, so a double submit answers `:already_converted`, backed by `leads_converted_check`.
  - An existing organisation is found by id and then share-locked, so an archive that commits first is refused as "has been archived". A pick from the list with New organisation chosen is refused before any write (F-58).
  - The contact goes through `Clients::Invite#save_without_sending`, which locks an existing account's row before its checks. Any error or `RecordNotUnique` rolls the whole transaction back. The email is enqueued only after the commit.
  - Lock order: a conversion takes lead, then organisation (share), then user. The Contacts tab takes user, then organisation (key share). An organisation archive takes the organisation only, and proposal issuance takes proposal, lead, client. No cycle.
  - The migration is reversible, and the probe confirmed down and up.
- Security:
  - `convert?` is authorized on the class before the lead is loaded through `policy_scope`, so other staff and client users get 403. Parameters go through `params.expect` with a fixed field list.
  - Organisation and contact names render escaped in the form, flashes, the lead page, the timeline and the dashboard; nothing uses `raw` or `html_safe`. Audit metadata holds only ids and booleans.
  - Brakeman reports no warnings.
- Performance: the dashboard runs four counts and one preloaded activity query, and `spec/requests/admin/dashboards_spec.rb:123` keeps its query count flat. The pipeline card reads only a column. The lead page adds two single-row lookups for a converted lead.
- UI evidence: the scratch browser probe measured each timeline entry at 24 px from the list's left edge and the icon 4 px below the entry's top. Entries took 748 of 768 px on the lead page and 906 of 926 px on the dashboard. A screenshot of the dashboard showed full-width entries.

## Findings

- F-58 [P3]: closed. The guard holds under mutation, and the defect its repair introduced (F-59) is repaired.
- F-59 [P2]: closed. The blank option is always rendered, the mutation and browser probe confirm it, and no new defect was found.
- F-26, F-33, F-37, F-41, F-45 [P3]: re-examined because this delta touched their files; still open, with notes added.
- No new findings.

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run (unavailable without the network). The delta changes no dependency.
- `bin/ci` was not run as one command. Its RuboCop, Brakeman and RSpec steps passed separately.
- `/check` was not run (not required). The browser evidence comes from the committed system spec and a scratch probe, not a dev-server walkthrough.
- The dashboard's recent activity sorts every visible lead activity to take the newest 10. For administrators that is the whole `lead_activities` table, and no index serves a global `occurred_at` order. This is harmless at the current data size; unverified at scale.
- The migration was checked in a rolled-back test-database transaction, not by `db:migrate` / `db:rollback` on the development database.

## Try it now

Run or do:

1. Start the app with `bin/dev`, then sign in at http://localhost:3000/login as `admin@example.test` with password `development-only-password`. The sign-in code arrives at http://localhost:3000/letter_opener.
2. In a private browser window, send an enquiry from http://localhost:3000/contact. Use a company name and an email address that no account uses yet.
3. Back in the signed-in window, open http://localhost:3000/admin/leads and click the new lead's name. Under **Stage**, choose **Won** and click **Change stage**.
4. Click **Convert to client**. Leave **New organisation** chosen, with the name and country filled from the lead, and the role **Owner**. Click **Convert to client**.
5. Click the organisation's **Contacts** tab, then open http://localhost:3000/letter_opener.
6. Open the lead again from **Leads**, then open the dashboard at http://localhost:3000/admin.

Expected:

- After step 4 you land on the new organisation's page with "Converted <name> into <company>. Invitation sent to <email>."
- The Contacts tab lists the person with an **Invited** badge, and letter_opener has an invitation email to that address.
- The lead page reads "Converted to <company> on <today's date> by Avery Admin", with the organisation's name as a link. It has no stage controls and no **Convert to client** button, and its Activity list includes "Converted to <company>".
- The dashboard shows four tiles: **New enquiries**, **Qualified leads**, **Pending proposals** and **Follow-ups due**. Under **Recent activity**, the newest entry names the lead, then "Converted to <company>" and "Avery Admin", starting right beside its icon.

This proves:

A Won lead becomes a client organisation, with its contact invited to the portal as an owner. The lead then stays Won, links to the organisation and offers no second conversion. The dashboard's work queues and recent activity reflect it.
