# Feature: Proposal expiry and revisions

**From build-plan:** feature 22d
**Build attempt:** 1
**Status:** verified
**Branch:** feature/proposal-expiry-and-revisions

## Goal

This feature finishes feature 22 (P3-13's `ProposalExpiryJob`, and P3-14).

- **Expiry:** an issued proposal still waiting for a decision after its expiry date moves to `expired` on its own, once a day.
- **Revisions:** staff can revise an issued proposal that wasn't accepted. **Revise** copies its terms, lines and milestones into a new draft linked by `revision_of_id`. The original stays as issued history.
- **One live link:** when the revision is issued, an original that is still open closes, so the recipient only ever has one working link.

## In scope

- **Data:**
  - `proposals.expired_at`.
  - `proposals.revision_of_id`: a foreign key to `proposals`, with a unique index (one revision per proposal).
  - Check constraints for both columns.
- **Model:**
  - `expired` joins the status enum, and `expired_at` joins `CHANGEABLE_AFTER_ISSUE`.
  - New associations `belongs_to :revision_of` and `has_one :revision`, plus `Proposal#revisable?`.
  - The issue rules refuse a revision whose original was accepted after the revision was started.
- **`ProposalExpiryJob`:**
  - Runs every day at 00:15 Pacific/Auckland on the `low` queue (`config/recurring.yml`, production).
  - Each `sent` or `viewed` proposal whose `expires_on` is before today moves to `expired` and gets `expired_at` and a `proposal.expired` audit entry from `system`.
  - Each proposal is handled under its own row lock, with the rule checked again inside the lock. A second run changes nothing.
- **`Crm::ProposalRevision`:**
  - Under the original's row lock, it copies a revisable proposal into a new draft and writes a `proposal.revised` audit entry.
  - A proposal that already has a revision returns that revision and creates nothing.
- **Revise from the admin proposal page:**
  - The button posts to `/admin/proposals/:proposal_id/revision`, guarded by the new `revise?` policy method.
  - The page shows **Revise**, **Open revision** or a restore note, depending on the state.
  - The header adds "· Expired <date>", and the page shows "Revision of <number>" or "Revised as <number or draft>" as links.
- **Issuing a revision** (`Crm::ProposalIssuance`):
  - It also locks the original.
  - It refuses the issue when the original has been accepted.
  - In the same transaction, it closes an original that is still `sent` or `viewed`: status `expired`, `expired_at` set to the issue time, and a `proposal.expired` audit entry with reason `revised`. The original's review link stops working.
- **The `expired` badge:** neutral (`badge-ghost`), in `StatusBadgeHelper` and `docs/design-system.md` §8.
- **Docs:** the schema, authorization, architecture, integrations and design-system docs.

## Out of scope

- **Notifications:** no staff notification or email when a proposal expires; the plans ask for none.
- **Recipient-facing changes:** the snapshot, PDF and issue email stay as they are. They don't tell the recipient that a revision replaces an earlier proposal.
- **Restricted revisions:** revising an accepted proposal, more than one revision per proposal, and deleting drafts.
- **Lead timeline:** no entries for expiry or revision. Issuing a revision adds the usual "Issued proposal …" entry through the existing issue code.
- **Later features:** portal proposals, lead conversion and the dashboard (feature 23).
- **Open findings:** F-49 (`Proposal#update_draft`) and the other open findings stay as they are.

## Build loop

- `workflow.stepReview` is `feature`, so the steps run in order without a pause after each one.
- Each step ends with its focused specs passing. After the last step, `bin/ci` runs once, followed by one review packet.
- `workflow.checkpointCommits` is `disabled`, and `/complete` makes the single feature commit.
- The `when-sensitive` independent review is selected: this feature adds a migration, a job that changes shared persisted data, and status changes that close public links.

## Build steps

- [x] **Step 1: Data and model.**
  - Add migration `db/migrate/20261216120000_add_expiry_and_revision_to_proposals.rb`, using only reversible `change` operations:
    - `add_column :proposals, :expired_at, :datetime`.
    - `add_reference :proposals, :revision_of, type: :uuid, foreign_key: { to_table: :proposals }, index: { unique: true }`.
    - Check `proposals_expired_check`: `status <> 'expired' OR expired_at IS NOT NULL`.
    - Check `proposals_revision_of_check`: `revision_of_id IS NULL OR revision_of_id <> id`.
    - Update `db/schema.rb`.
  - In `Proposal`:
    - Add `expired: "expired"` to the status enum, and `expired_at` to `CHANGEABLE_AFTER_ISSUE`.
    - Add `belongs_to :revision_of, class_name: "Proposal", optional: true, inverse_of: :revision` and `has_one :revision, class_name: "Proposal", foreign_key: :revision_of_id, inverse_of: :revision_of`.
    - Add `revisable?`: `sent?`, `viewed?`, `rejected?` or `expired?`.
    - Update the class comment for 22d.
  - Map `expired` to `badge-ghost` in `StatusBadgeHelper`.
  - Add an `:expired` trait to `spec/factories/proposals.rb`: issued, then `status: "expired"` and `expired_at`, set through `update_columns`.
  - Done when the model specs show:
    - an issued proposal can move to `expired` with `expired_at`, but its terms still can't change;
    - `revisable?` is true only for sent, viewed, rejected and expired;
    - the database refuses `expired` without `expired_at`, a second revision of one proposal, and a proposal that is its own revision;
    - `status_badge "expired"` renders `badge-ghost`.
  - Also done when the migration runs, rolls back and runs again cleanly.
- [x] **Step 2: `ProposalExpiryJob`.**
  - Create `app/jobs/proposal_expiry_job.rb`, modelled on `FollowUpReminderJob`:
    - `queue_as :low` and `perform(now: Time.current)`; today is `now.to_date` in the app time zone (Pacific/Auckland).
    - It collects the ids of `sent` or `viewed` proposals with `expires_on` before today.
    - For each id, inside a transaction, it reloads the proposal through the same scope with `lock` and skips it if it's no longer due.
    - Otherwise it calls `update!(status: "expired", expired_at: now)` and `AuditLog.record!(action: "proposal.expired", auditable:, client_organization:, metadata: { "number" => number, "reason" => "expiry_date" })`, which records actor label `system`.
  - Add the task to `config/recurring.yml` under `production`:
    ```yaml
      proposal_expiry:
        class: ProposalExpiryJob
        queue: low
        schedule: "15 0 * * * Pacific/Auckland"
    ```
    The zone is in the schedule itself, so the run time doesn't depend on `SolidQueue.time_zone`.
  - Done when `spec/jobs/proposal_expiry_job_spec.rb` shows:
    - a proposal that expired yesterday becomes `expired`, with `expired_at` and one `proposal.expired` audit row from `system`;
    - one that expires today is untouched, because expiry is inclusive;
    - drafts, accepted, rejected and already expired proposals are untouched;
    - a second run changes nothing;
    - a proposal that stops being due after the ids are collected (for example, accepted in between) is left alone, and that example fails if the check under the lock is removed;
    - the review link of an expired proposal is refused (`Proposal.find_for_review` returns nil).
  - Also done when a new `spec/config/recurring_schedule_spec.rb` loads `config/recurring.yml` and shows that the `proposal_expiry` task is valid for Solid Queue and runs next at 00:15 Pacific/Auckland.
    - Check the exact `SolidQueue::RecurringTask` API for solid_queue 1.7.0 through Context7 before writing it.
- [x] **Step 3: `Crm::ProposalRevision`.**
  - Create `app/services/crm/proposal_revision.rb`, used as `Crm::ProposalRevision.new(original, actor:)`. `call` returns one of `:revised`, `:existing`, `:not_revisable` or `:invalid`, and `revision` holds the draft for `:revised` and `:existing`.
  - Under `original.with_lock` (which reloads the original):
    1. Return `:existing` when `original.revision` exists.
    2. Return `:not_revisable` unless `original.revisable?`.
    3. Build the copy described in Data / contracts with `created_by: actor` and `revision_of: original`.
    4. Return `:invalid` when it doesn't save. An archived lead or client gives the existing `RESTORE_LEAD`/`RESTORE_CLIENT` error.
    5. Otherwise write `AuditLog.record!(action: "proposal.revised", actor:, auditable: original, client_organization: original.client_organization, metadata: { "number" => original.number, "revision_id" => revision.id })` and return `:revised`.
  - Done when `spec/services/crm/proposal_revision_spec.rb` shows:
    - every copied field, line and milestone matches the original, for both a percentage schedule and a fixed-amount schedule, and the totals are recalculated to the same values;
    - nothing that isn't copied is copied;
    - the original is unchanged;
    - a draft and an accepted proposal give `:not_revisable` with nothing written;
    - a second call gives `:existing` with the same revision and no new audit row;
    - an archived lead gives `:invalid` with the restore message and nothing written;
    - in a two-thread concurrency example, two revisions at once make exactly one draft and one audit row.
- [x] **Step 4: Revise from the admin proposal page.**
  - Add `revise? = create?` to `Admin::ProposalPolicy`.
  - Add the route `resource :revision, only: :create` inside the `admin/proposals` module scope.
  - Create `Admin::Proposals::RevisionsController#create`:
    - It authorizes the class first, so staff without access get 403, never 404.
    - It loads the original through `policy_scope`, calls the service and redirects with 303 (messages in Data / contracts).
  - `Admin::ProposalsController#show` also preloads `:revision_of` and `:revision`.
  - `admin/proposals/show.html.erb` gains:
    - a **Revise** `button_to` (outline) for a revisable proposal with no revision, when `revise?` allows it and the lead or client isn't archived;
    - otherwise the text "Restore the lead to revise this proposal." (or "client");
    - an **Open revision** link when a revision exists;
    - "· Expired <date>" in the issued line;
    - a line with "Revision of <number>" and/or "Revised as <number, or "a draft">", each a link.
  - Done when `spec/requests/admin/proposals/revisions_spec.rb` and the extended `spec/requests/admin/proposals_spec.rb` show:
    - staff without `can_manage_leads` get 403;
    - an unknown id gives 404;
    - Revise on a sent, viewed, rejected and expired proposal each redirects to the new draft's edit page;
    - a second Revise redirects to the existing revision;
    - a draft and an accepted proposal are refused with their alerts and nothing written;
    - an archived lead is refused with the restore alert;
    - the show page offers Revise, Open revision, the restore note or nothing, as each state requires;
    - the show page shows the Expired date and both revision links, and all text is escaped.
- [x] **Step 5: Issuing a revision closes the original.**
  - In `Crm::ProposalIssuance#call`, inside the existing lock and before `lock_parties`, lock `proposal.revision_of`, if any. The lock order becomes revision, original, lead, client.
  - Add a rule to `Proposal#issuable` (`:issue` context): when `revision_of&.accepted?`, add the base error "The original proposal <number> has been accepted, so this revision can't be issued."
    - The issue page lists it up front.
    - The service returns `:invalid` with nothing written and no number used.
  - After `issue`, if the original is `sent` or `viewed`:
    - call `original.update!(status: "expired", expired_at: issued_at)`;
    - write `AuditLog.record!(action: "proposal.expired", actor:, auditable: original, client_organization: original.client_organization, metadata: { "number" => original.number, "reason" => "revised", "revision_id" => proposal.id, "revision_number" => proposal.number })`.
  - A rejected or expired original is left untouched.
  - The issue notice adds "<original number> is now expired." when the original was closed.
  - Done when the extended `spec/services/crm/proposal_issuance_spec.rb` and the request specs show:
    - issuing a revision of a viewed original expires the original with `expired_at` equal to the issue time and one audit row, and the original's review link is refused;
    - a rejected or expired original is untouched;
    - an accepted original makes the issue `:invalid`, with the message on the issue page and nothing written;
    - accepting the original after the revision was issued answers `:unavailable`;
    - issuing an ordinary draft behaves exactly as before.
- [x] **Step 6: System spec and docs.**
  - Create `spec/system/proposal_revision_spec.rb`:
    1. An administrator opens a viewed proposal and clicks **Revise**.
    2. They change the title on the draft and save, then issue it.
    3. The original's page shows **Expired**, "· Expired <date>" and "Revised as <number>".
    - Run `expect_wcag_clean` on every page state shown.
  - Update the docs:
    - `docs/database-schema.md`: the columns, checks, index, migration list and the revision relation.
    - `docs/authorization.md`: the §3.1 row with the revise route and `revise?`; the Commercial audit list gains `proposal.revised` and `proposal.expired`.
    - `docs/architecture.md` §6.3: `Crm::ProposalRevision`, the issue closing the original, and the expiry job.
    - `docs/integrations.md` §6.2: the `ProposalExpiryJob` row (daily 00:15 Pacific/Auckland, `low` queue, 22d).
    - `docs/design-system.md` §8: `expired` is neutral.
  - Done when the system spec passes with axe clean and the docs match the code.
- [x] **Step 7: Repair review findings F-54 and F-55.** Tests only; no product code changes.
  - F-54: in `spec/services/crm/proposal_issuance_spec.rb`, add a two-thread example using the existing `concurrency:` metadata.
    - Thread A accepts the viewed original through `Crm::ProposalAcceptance` and keeps its transaction open.
    - Thread B issues the revision and must still be waiting when A is released.
    - Expect: B answers `:invalid`; the original stays `accepted`, with its `accepted_at` and its acceptance row; no `proposal.issued` or `proposal.expired` row exists; the revision stays an unnumbered draft; no number is used.
    - The rows it commits are deleted by id, children first, pass or fail, as in the other race examples.
  - F-55: in `spec/system/proposal_revision_spec.rb`, call `expect_wcag_clean` on the draft that **Revise** opens and on the issued revision's page.
  - Done when both specs pass. The new race example must fail when `lock_original` is replaced by an unlocked `proposal.revision_of`; check this with a temporary change that is then reverted. Then mark F-54 and F-55 `fixed`.

## Files / areas

- **Migration and schema:** `db/migrate/20261216120000_add_expiry_and_revision_to_proposals.rb`, `db/schema.rb`.
- **Model and helper:** `app/models/proposal.rb`, `app/helpers/status_badge_helper.rb`.
- **Job and schedule:** `app/jobs/proposal_expiry_job.rb`, `config/recurring.yml`.
- **Services:** `app/services/crm/proposal_revision.rb` (new) and `app/services/crm/proposal_issuance.rb`.
- **Authorization and routing:** `app/policies/admin/proposal_policy.rb`, `config/routes.rb`.
- **Controllers:** `app/controllers/admin/proposals/revisions_controller.rb` (new), `app/controllers/admin/proposals/issues_controller.rb` (the notice), `app/controllers/admin/proposals_controller.rb` (preloads).
- **View:** `app/views/admin/proposals/show.html.erb`.
- **Specs:**
  - `spec/factories/proposals.rb`;
  - `spec/models/proposal_spec.rb`;
  - `spec/helpers/status_badge_helper_spec.rb`, if it exists, or the existing badge spec;
  - `spec/jobs/proposal_expiry_job_spec.rb`;
  - `spec/config/recurring_schedule_spec.rb`;
  - `spec/services/crm/proposal_revision_spec.rb`;
  - `spec/services/crm/proposal_issuance_spec.rb`;
  - `spec/requests/admin/proposals/revisions_spec.rb`;
  - `spec/requests/admin/proposals_spec.rb`;
  - the issue request spec;
  - `spec/system/proposal_revision_spec.rb`.
- **Docs:** `docs/database-schema.md`, `docs/authorization.md`, `docs/architecture.md`, `docs/integrations.md`, `docs/design-system.md`.

## Data / contracts

- **New columns:**
  - `proposals.expired_at` is a timestamptz, set when the proposal moves to `expired`: by the job, to the run time, or by a revision's issue, to `issued_at`.
  - `proposals.revision_of_id` is a uuid, nullable, with a foreign key to `proposals` (default restrict; proposals are never deleted) and a unique index.
  - It is set only by `Crm::ProposalRevision` when the draft is created. It is never a form parameter, and after issue `CHANGEABLE_AFTER_ISSUE` excludes it.
- **Statuses:**
  - `expired` is terminal; nothing moves a proposal out of it.
  - The review token embeds `sent? || viewed?`, so expiring a proposal kills its links with no other change.
  - `open_for_review?` already refuses a proposal after its expiry date, so the job changes what staff see and records the event; it doesn't open a gap.
- **Expiry rule:**
  - A proposal is open through its whole expiry date (Pacific/Auckland, `Date.current`).
  - The 00:15 run on the next day expires `sent` and `viewed` proposals with `expires_on < today`.
  - Drafts, accepted, rejected and expired proposals are never touched.
- **What a revision copies:** from the original's columns, which are frozen since issue and match its snapshot:
  - the proposal fields `title`, `recipient_name`, `recipient_email`, `scope`, `deliverables`, `timeline`, `billing_model`, `currency`, `tax_rate_bps`, `tax_label`, `payment_terms`, `terms_and_conditions`, `expires_on`, `lead_id` and `client_organization_id`;
  - each line's `description`, `quantity` and `unit_amount_cents`, in order;
  - each milestone's `title`, `description`, `due_on` and either `percentage_bps` (percentage schedule) or `amount_cents` (fixed-amount schedule), in order, with `milestone_split` set to the original's.
  - Totals and milestone amounts are recalculated by the model as for any draft.
- **What a revision doesn't copy:** `number`, `issued_at`, `snapshot`, `snapshot_digest`, `status` (the revision is `draft`), `first_viewed_at`, `accepted_at`, `rejected_at`, `expired_at`, the PDF, the decision and the timestamps. `created_by` is the staff member who clicked **Revise**.
  - A past `expires_on` is copied as is. The existing issue rule asks for a new date ("Change the expiry date to today or later before issuing.").
  - Build a new `Proposal`; never `dup` the original.
- **Revise endpoint:** `POST /admin/proposals/:proposal_id/revision` (`admin_proposal_revision_path`). Every outcome answers with a 303 redirect:
  - `:revised` → `edit_admin_proposal_path(revision)`, notice "Started a revision of <number>. Change what you need, then issue it."
  - `:existing` → `admin_proposal_path(revision)`, notice "<number> already has a revision."
  - `:not_revisable` → `admin_proposal_path(original)`, alert "Drafts are edited directly, not revised." for a draft, or "An accepted proposal can't be revised." for an accepted proposal.
  - `:invalid` → `admin_proposal_path(original)`, alert the model's base error (`RESTORE_LEAD` or `RESTORE_CLIENT`).
- **Issuing a revision:**
  - Lock order: revision, original, lead, client. `Crm::ProposalAcceptance` and the job lock one proposal each, so no path locks an original before its revision.
  - If the recipient accepts the original first, the issue is refused. If the revision is issued first, a later accept or reject of the original is `:unavailable`.
- **Audit entries** (`audit_logs`; numbers and ids only, never recipient text):
  - `proposal.revised`: actor is the staff member; auditable is the original; metadata is `number` and `revision_id`.
  - `proposal.expired` from the job: actor label `system`; metadata is `number` and `"reason" => "expiry_date"`.
  - `proposal.expired` from a revision's issue: actor is the staff member who issued; metadata is `number`, `"reason" => "revised"`, `revision_id` and `revision_number`.
- **Display:**
  - Numbers and titles are rendered as escaped text in links.
  - `expired_at` is shown with `l(date, format: :long)` inside a `<time datetime>` element.

## Testing

- **Baseline:** before this spec, `bin/ci` on main (`2056d66`) passed with 1975 examples and 0 failures.
- **Focused specs per step:** `bundle exec rspec <files>`.
- **Concurrency:** the revise example uses the existing `concurrency:` metadata. List every table the group writes: `proposals`, `proposal_items`, `proposal_milestones`, `audit_logs`, and the tables its setup needs. Delete any other rows by id, children first.
- **Job time:** job specs freeze time at a known Pacific/Auckland moment and pass `now:`.
- **System spec:** it's in `spec/system/`, needs Chrome, and runs `expect_wcag_clean` on every page state it shows.
- **Final gate:** `bin/ci`. It covers RuboCop, the audits, Brakeman and the full RSpec suite, system specs included.

## Notes for the AI

- **Dates and times:**
  - "Today" is `Date.current` (`config.time_zone` is Pacific/Auckland), as in 22a to 22c.
  - Don't compare against UTC dates.
- **Originals are frozen:**
  - Never change an original's terms. Only `status` and `expired_at` may change after issue.
  - `issued_terms_unchanged` must stay in force, and lines and milestones stay read-only.
- **No new mechanisms:** no `closed_by`, `superseded` status, notification, mailer or new audit actor label. The answers below need none.
- **Forms:** `Admin::ProposalForm`'s permitted params must not gain `revision_of_id`. Check that they don't include it.
- **Revise is a POST:** use `button_to`, as the organisation archive buttons do, never a GET link.
- **Job pattern:** keep the job's pattern identical to `FollowUpReminderJob`: collect ids, then re-check through the same scope under the lock. Finding F-43 shows why a spec must fail when the re-check is removed.
- **Locks:** `with_lock` reloads the original, so read `original.revision` and its status only inside the lock.
- **Commits:** none from `/implement`, apart from the one approved independent-review checkpoint. `/complete` makes the feature commit.

## Decisions

The user answered these on 2026-12-16 and chose the recommended option each time.

1. **Which proposals can be revised:** sent, viewed, rejected and expired, but not accepted. An accepted proposal's terms are agreed; later changes go through project change requests.
2. **What happens to an open original:** issuing its revision closes it. It becomes `expired`, noted as replaced by the revision, so its link stops working. If the recipient accepts the original first, issuing the revision is refused.
3. **How many revisions:** one per proposal, enforced by a unique index on `revision_of_id`. A second **Revise** opens the existing revision. To revise again, staff revise the revision.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":23117,"specSha256":"a78cc82eedf5a00af063d0f4accfa046743d655b470b8a73a11d1d93de53f1a5","branch":"refs/heads/feature/proposal-expiry-and-revisions","head":"95f66ac5696aa1700a27d4b5daf6df7d948a03df","baseRef":"refs/heads/main","baseCommit":"2056d664e4fdd6dc2226e04769759cf364b89503","sourceTree":"e0fbf0c299de85bc7ade6129eed77d15e6e2bba6","landing":"local-merge","absentOptional":[]} -->

## Findings

### 22d/F-54 [P2] closed - No spec fails when issuing a revision stops locking its original

**File:** app/services/crm/proposal_issuance.rb:47 (also spec/services/crm/proposal_issuance_spec.rb:172)
**Found:** 2026-12-18 by /audit independent (scope: current; lens: tests)
**Why it matters:** The spec's contract for issuing a revision has two orders. If the recipient accepts the original first, the issue is refused. If the revision is issued first, a later decision on the original is `:unavailable`. `lock_original` keeps that promise by taking the original's row lock before `issuable` and `close` read its status, and the committed code is correct. The new examples cover both orders, but only one after the other, so the original is never decided while an issue is in progress. A scratch mutation, loaded only into the test process, replaced `lock_original` with `proposal.revision_of`, which takes no lock. All 50 examples in `spec/services/crm/proposal_issuance_spec.rb` and `spec/requests/admin/proposals/issues_spec.rb` still passed. A scratch probe under the same mutation (outside the repo, then deleted) committed an acceptance between the unlocked read and the close, by wrapping `lock_parties`. The issue answered `:issued` and moved the accepted original to `expired`, which left its `accepted_at` and its acceptance row in place. A real race without the lock ends the same way, because `close` updates the stale in-memory original and the database checks allow `expired` with an `accepted_at`. A later refactor that drops the lock would therefore let the recipient's signed acceptance be silently overwritten, and the suite would not notice. No other spec races a decision against a revision's issue. This is the same kind of gap that F-43 records for the reminder job, on a path with a higher cost.
**Suggested fix:** Add a two-thread example next to "two issues of the same draft at once" (line 247), using the existing `concurrency:` metadata and listing every table it writes. Thread A runs `Crm::ProposalAcceptance` on the original inside a transaction that it keeps open after deciding. Thread B issues the revision and must still be waiting when A is released. Then expect B to answer `:invalid`, the original to stay `accepted` with no `proposal.expired` row, and the revision to remain an unnumbered draft. Optionally add the reverse order, where B issues and holds and A's acceptance waits and then answers `:unavailable`. No current requirement is lost.
**Resolution:** Fixed in feature 22d step 7. `spec/services/crm/proposal_issuance_spec.rb:307` adds "a decision on the original while its revision is issued" (`concurrency: %w[ proposal_acceptances email_deliveries document_sequences ]`). Thread A accepts the viewed original through `Crm::ProposalAcceptance` and holds its transaction. Thread B issues the revision and must still be waiting when A is released. Then B answers `:invalid`, the original stays `accepted` with `accepted_at` and its one acceptance row, no `proposal.issued` or `proposal.expired` row exists, the revision stays an unnumbered draft, and no number is used. The rows it commits are deleted by id, children first, pass or fail. A temporary change that replaced `lock_original` with an unlocked `proposal.revision_of` made it fail (`expected [:accepted, :invalid]`, got `[:accepted, :issued]`). The file was then restored with no diff, and the test database was empty afterwards. The optional reverse order was not added: there, a waiting acceptance is held by the original's row lock, which `close`'s update takes even without `lock_original`, so it would not catch this regression; the acceptance's own lock is already raced in `spec/services/crm/proposal_acceptance_spec.rb`. `bundle exec rspec spec/services/crm/proposal_issuance_spec.rb`: 25 examples, 0 failures. Closed 2026-12-18 by /audit independent (fresh subagent, target 95f66ac): re-reviewed. The example at `spec/services/crm/proposal_issuance_spec.rb:307-375` passes on the target, and `lock_original` (`app/services/crm/proposal_issuance.rb:47`) is unchanged since 80b3fd4. A scratch mutation, loaded only into the test process, replaced `lock_original` with the unlocked `proposal.revision_of`. The example then failed (`expected [:accepted, :invalid]`, got `[:accepted, :issued]`), while the other 50 examples in the issuance and issue request specs passed. A row count of the test database afterwards found no rows, so the example's id-based cleanup also holds when the issue goes through. The repair changed only that spec and added no new defect.

### 22d/F-55 [P3] closed - The revision system spec skips the axe check on two of the page states it shows

**File:** spec/system/proposal_revision_spec.rb:17 (also spec/system/proposal_revision_spec.rb:31)
**Found:** 2026-12-18 by /audit independent (scope: current; lens: tests)
**Why it matters:** Step 6 says to run `expect_wcag_clean` on every page state shown, and the Testing section says the same. The example checks the original's page, the saved draft, the issue page and the expired original. It skips two states it passes through. The first is the edit page that Revise opens, with the "Started a revision of <number>" notice (lines 17-22). The second is the issued revision's page, with the "<number> is now expired." notice (lines 31-33). Both are existing templates whose only new content is the flash text. A scratch system probe (outside the repo, then deleted) ran `expect_wcag_clean` on both states, and both passed. The pages are accessible today; the gap is that the spec checks less than its contract says. This is the same pattern as F-53.
**Suggested fix:** Call `expect_wcag_clean` after the "Started a revision of" text appears, and again after the "is now expired." text appears. No current requirement is lost.
**Resolution:** Fixed in feature 22d step 7. `spec/system/proposal_revision_spec.rb` now calls `expect_wcag_clean` on the draft that Revise opens (line 21, after the "Started a revision of" notice and the copied title) and on the issued revision's page (line 35, after the "is now expired." notice), so all six page states the example shows are checked. `bundle exec rspec spec/system/proposal_revision_spec.rb`: 1 example, 0 failures. Closed 2026-12-18 by /audit independent (fresh subagent, target 95f66ac): re-reviewed. `expect_wcag_clean` now runs at `spec/system/proposal_revision_spec.rb:21`, after the "Started a revision of" notice and the copied title, and at line 35, after the "is now expired." notice, so every page state the example passes through is checked. The spec passed in the full suite and again on its own in headless Chrome (1 example, 0 failures). The repair added only those two calls.

## Independent review

**Status:** passed
**Target commit:** 95f66ac5696aa1700a27d4b5daf6df7d948a03df
**Base commit:** 2056d664e4fdd6dc2226e04769759cf364b89503
**Base ref:** main
**Spec hash:** a78cc82eedf5a00af063d0f4accfa046743d655b470b8a73a11d1d93de53f1a5
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-17T22:55:58Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-17T23:05:28Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`, `git diff HEAD --quiet` (excluding the two evidence files): pass, checked before the review and again before this receipt. HEAD, the merge base and the spec hash match the request. Only `blueprint/context/review.md` and `blueprint/context/findings.md` differ. The spec is tracked, so no snapshot applies.
- `bin/rubocop`: pass (406 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- `bundle exec rspec`: pass (2035 examples, 0 failures, system specs included)
- `bundle exec rspec spec/system/proposal_revision_spec.rb`: pass (1 example, 0 failures, headless Chrome with axe)
- `RAILS_ENV=test bin/rails runner <scratch row-count script outside the repo>`: pass (no rows left after the full suite or after the mutation run below)
- `bundle exec rspec -r <scratch mutation outside the repo: lock_original reads proposal.revision_of without a lock> spec/services/crm/proposal_issuance_spec.rb spec/requests/admin/proposals/issues_spec.rb`: failed as expected (51 examples, 1 failure: the F-54 race example at line 333 got `[:accepted, :issued]`; the test database was empty afterwards)
- `bundle exec rspec -r <scratch mutation outside the repo: the expiry job locks by id without the re-check> spec/jobs/proposal_expiry_job_spec.rb`: failed as expected (6 examples, 1 failure: the re-check example at line 56)
- `RAILS_ENV=test bin/rails runner <scratch migration probe outside the repo>`: pass. Inside one rolled-back transaction, `down` removed both columns, both checks, the foreign key and the unique index, and `up` restored them. Nothing was dumped and `schema_migrations` was not touched.
- `bin/bundler-audit`, `bin/importmap audit`: unavailable (not run: they consult advisory data that may need the network, and the delta changes no Gemfile, Gemfile.lock or importmap)
- `bin/ci`: unavailable as one command (it also runs setup and the two audits above); its RuboCop, Brakeman and RSpec steps ran separately above
- `/check`: not run (not required by the request)

## Evidence

- Reviewed all 33 changed paths in `2056d66..95f66ac` against the verified spec:
  - the migration and schema;
  - `Proposal` (enum, `CHANGEABLE_AFTER_ISSUE`, the revision associations, `revisable?`, the issue rule) and `StatusBadgeHelper`;
  - `ProposalExpiryJob` and `config/recurring.yml`;
  - `Crm::ProposalRevision` and `Crm::ProposalIssuance`;
  - `Admin::ProposalPolicy`, the route, `Admin::Proposals::RevisionsController`, `IssuesController` and `ProposalsController#show`;
  - the show and issue views, the five docs, the factory, and the model, helper, policy, job, config, service, request and system specs.
- I also followed callers and contracts in `Crm::ProposalAcceptance`, `Proposal#record_first_view`, `find_for_review` and the review token, `FollowUpReminderJob`, `GenerateDocumentPdfJob`, `ProposalMailer#issued`, `AuditLog.record!`, `Admin::ProposalForm`, `ProposalItem`/`ProposalMilestone` recalculation and read-only rules, `Lead#archive!`/`change_stage`, `Admin::BaseController`, `config/queue.yml` and `spec/support/concurrency.rb`.
- Data integrity:
  - Every status change runs under the row lock of the proposal it changes.
  - The job re-reads each proposal through the same rule with `FOR UPDATE`, so a row that was decided or expired after the ids were read is skipped.
  - The revision service checks for an existing revision and for `revisable?` under the original's lock. The unique index and the self-reference check back the model.
  - Issuing a revision locks it, then its original, then the lead and client. The acceptance, first view, job and revision service each lock one proposal, so no path takes an original before its revision. Issuing refuses an accepted original, and an original still open is moved to `expired` with `expired_at = issued_at` in the same transaction.
  - `revision_of_id` is in no permitted form parameter and not in `CHANGEABLE_AFTER_ISSUE`. Issued terms, lines and milestones stay frozen.
  - The migration uses only reversible `change` operations, and the probe confirmed down and up.
- Security:
  - The revise route is a POST through `button_to` (CSRF token). It authorizes `revise?` on the class before any lookup and loads the original through `policy_scope`.
  - Audit metadata holds only numbers and ids.
  - New view text is ERB-escaped numbers and fixed strings; nothing uses `raw` or `html_safe`.
  - An expired proposal's review token is refused because the token embeds `sent? || viewed?`. The specs check this with `find_by_token_for`, so the date rule can't hide a regression.
  - Brakeman reports no warnings.
- Performance:
  - `show` preloads `revision_of` and `revision`, and the issue pages preload `revision_of`. The lists read only `status`.
  - The job is a daily per-row locked loop, the same pattern as `FollowUpReminderJob`.
  - The revision copy loads the original's lines and milestones once.
- Tests:
  - Every done-when in Steps 1 to 7 has a passing example, including both real-transaction races.
  - The job example uses an Auckland time whose UTC date is the day before, so it would catch a UTC-date bug.
  - The schedule spec checks the cron with Fugit, the parser Solid Queue uses, including across a daylight-saving change.
  - The two mutations above confirm the job re-check example (Step 2) and the F-54 race example (Step 7) each fail without the guard they cover.
  - No focused, skipped or pending examples were added.
- F-55 re-review: `expect_wcag_clean` runs at `spec/system/proposal_revision_spec.rb:21` and `:35`, covering the two states the finding named, and the spec passes.
- Open findings whose files the delta touched were re-examined and remain open: F-26 (`docs/authorization.md:335`), F-33 (`docs/design-system.md:209`, `:212`), F-49 (`Proposal#update_draft`, unchanged) and F-51 (`Proposal#party`, line 191, still no caller).

## Findings

- No new findings
- F-54 [P2]: closed, the new race example fails when `lock_original` stops locking
- F-55 [P3]: closed, both missing axe checks are present and pass
- F-26, F-33, F-49, F-51 [P3]: re-examined, still open
- No P0 or P1 finding is open or fixed

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run; the delta changes no dependencies.
- `bin/ci` was not run as one command; its RuboCop, Brakeman and RSpec steps were run separately.
- `/check` was not run (not required), and no dev server was started. Browser evidence comes from the system spec in headless Chrome.
- The production schedule was checked with Fugit only. No Solid Queue scheduler ran the task, because the test environment has no queue database.
- An issue email for an original that is still queued or being retried when its revision is issued is still delivered. `GenerateDocumentPdfJob` skips only drafts, and `ProposalMailer#issued` does not check status, so that email would carry a review link that no longer works. This needs a job backlog or delivery retries (`EmailDeliveryJob` retries for a few minutes), and the spec keeps recipient emails unchanged.
- No example races the expiry job's row lock itself, only its re-check. A decision can't race the job, because decisions are refused after the expiry date. Without the lock, the worst case is a second `proposal.expired` row when a revision's issue or an overlapping run commits between the job's read and its update.

## Try it now

Run or do:

1. Start the app with `bin/dev`, then sign in at http://localhost:3000/login as `admin@example.test` with password `development-only-password`. The sign-in code arrives at http://localhost:3000/letter_opener.
2. Issue a proposal as in features 22a and 22b. From http://localhost:3000/admin/leads, open a lead and click **Draft proposal**. Fill in the recipient, the title, an **Expiry date** of today or later and one line item, then click **Save draft**, **Issue proposal** and **Issue and email**.
3. Open the email at http://localhost:3000/letter_opener and open its **Review the proposal online** link in a private browser window.
4. Back on the proposal's page, click **Revise**. Change the title, click **Save draft**, then **Issue proposal**. Read the issue page, then click **Issue and email**.
5. Click the original's number next to "Revision of" to open its page. Then reload the private window.

Expected:

- After **Revise**, the draft opens with "Started a revision of PRO-2026-NNNN. Change what you need, then issue it."
- The issue page reads "This revision replaces PRO-2026-NNNN, which expires, and the review link sent for it stops working."
- After issuing, the notice ends "PRO-2026-NNNN is now expired."
- The original's page has an **Expired** badge, and the line under the title ends "· Expired <today's date>". It shows "Revised as PRO-2026-MMMM", and an **Open revision** button replaces **Revise**.
- The private window shows "This link isn't available".

This proves:

An issued proposal can be revised into a new draft. Issuing that revision expires the original, links the two, and shuts off the review link the recipient already has. The daily expiry job runs only in production, so it isn't part of this path.
