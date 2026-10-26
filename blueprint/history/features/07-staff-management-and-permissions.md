# Feature: Staff management and permissions

**From build-plan:** feature 7
**Build attempt:** 1
**Status:** verified
**Branch:** feature/staff-management-and-permissions

## Goal

Administrators manage the internal team from `/admin/staff`. They can:

- invite a staff member by email, with a job role (Staff, Developer, Customer support or Bookkeeper), a job title and the four permission flags
- edit the role, job title and flags later

There is exactly one administrator, the account `bin/rails nodeva:create_admin` creates, and it has full control. Job roles are labels only; access comes from the four flags. The admin role can't be granted in the app (user decisions, 2026-10-26).
- resend a pending invitation
- deactivate an account, which ends its sessions, and reactivate it

The invitee opens `/invitations/:token`, chooses a password, and signs in. This covers P1-17 and its audit events from P1-15.

## In scope

- **User model:**
  - Invitation token: `generates_token_for :invitation`, valid 7 days. It becomes invalid once the invitation is accepted, and also when it is resent, because a resend writes a new `invitation_sent_at`.
  - `User#accept_invitation`, `User#reactivate!(by:)`, and a derived account status of `invited`, `active` or `deactivated`.
- **`Staff::Invite` service:** creates the user and the staff membership and records the audit events. It is also the invite form's model, so each error sits on its own field.
- **Mailer:** `InvitationMailer.staff_invitation` in HTML and text, plus a preview. It goes through the existing file delivery in development and test delivery in test.
- **Acceptance page:** the public `/invitations/:token` page uses the auth layout and sets the password.
- **Admin staff screens** at `/admin/staff`:
  - the list
  - the invite form
  - the edit form for role, job title and flags
  - deactivate, reactivate and resend actions
- **Navigation:** a Staff sidebar link, visible to administrators only.
- **Access rules:** every staff-management action is for administrators only. Non-admin staff get 403 on every `/admin/staff` route, and clients and visitors are handled by the existing area gates.
- **Single administrator:** the role select offers only `staff`, `developer`, `customer_support` and `bookkeeper`, and a submitted `admin` fails validation (`on: :staff_management`), so the app can't create or remove an administrator. The administrator can't deactivate their own account, and only the administrator can deactivate anyone, so the administrator always stays able to sign in.
- **Password reset:** resetting a password also marks a pending invitation accepted.
- **Audit events:**
  - `user.invited`
  - `staff.created`
  - `staff.permissions_changed`
  - `user.deactivated` (already exists)
  - `user.reactivated` (new)
  - `user.invitation_accepted` (new)
- **Docs:**
  - the new audit events in `docs/authorization.md` §7
  - the `invited` and `deactivated` badge statuses in `docs/design-system.md` §8

## Out of scope

- Administrator email MFA. It is feature 8; until then a new administrator signs in without a code, as today.
- Editing a staff member's name or email address, profile and password change, and the session list. Those belong to feature 9.
- Client invitations, which come in feature 17. The acceptance page and token are built per user, so feature 17 reuses them with its own mailer method.
- Deleting accounts. Deactivation is the only removal.
- The membership-level `staff_memberships.deactivated_at`. Deactivation uses `users.deactivated_at` through the existing `User#deactivate!`.
- Project assignment (feature 24), the shared `components/_table` (P3) and pagination. There are fewer than 20 staff.
- F-08 (the ADR-024 database race). Invites only create staff for new email addresses, so this feature adds no membership write that can race with a client membership.

## Build loop

`workflow.stepReview` is `feature` and checkpoint commits are disabled. Build every step in order with its focused specs, then run the full suite, RuboCop and Brakeman once, and present one review packet. This feature touches authentication, authorization and audit, so the independent review gate (`when-sensitive`) applies. `/complete` makes the work commit.

## Build steps

- [x] **1. Invitation and reactivation in the User model.**
  - Add to `User`:
    - `generates_token_for :invitation, expires_in: 7.days` with the block `[ invitation_sent_at, invitation_accepted_at ]`.
    - `invitation_pending?`, which is true when `invitation_accepted_at` is nil.
    - `account_status`: `"deactivated"`, `"invited"` or `"active"`, in that order of precedence.
    - `accept_invitation(password:, password_confirmation:)`. It mirrors `reset_password`: in one transaction it saves with presence required, sets `invitation_accepted_at`, and records `user.invitation_accepted`. It returns false with errors when invalid.
    - `reactivate!(by:)`. It clears `deactivated_at` and records `user.reactivated`; calling it again changes nothing.
  - The required-password validation applies to both `on: %i[ password_reset invitation ]`.
  - `reset_password` also sets `invitation_accepted_at` when it is nil.
  - **Done when** the model specs pass for each of these:
    - The token resolves within 7 days and not after (`travel`).
    - The token stops resolving after acceptance, and after a new `invitation_sent_at`.
    - `accept_invitation` rejects a blank or mismatched password, and on success sets the timestamp and records the audit row.
    - `reactivate!` is idempotent and records the audit row.
    - A reset marks a pending invitation accepted.
    - `account_status` gives the right value in each state.

- [x] **2. Invitation acceptance page.**
  - Routes: `resources :invitations, param: :token, only: %i[ show update ]`, giving `GET` and `PATCH /invitations/:token`.
  - `InvitationsController`:
    - `allow_unauthenticated_access`, `layout "auth"`.
    - Find the user with `User.active.find_by_token_for!(:invitation, params[:token])`.
    - Rescue only the not-found and invalid-signature errors: redirect to `login_path` with the alert "This invitation link is invalid or has expired. Ask a Nodeva Digital administrator for a new one."
  - The show page greets the user by name (escaped ERB), shows their email address, and asks for a password and confirmation. It uses `NodevaFormBuilder` with the `#{User::MINIMUM_PASSWORD_LENGTH}` hint and `autocomplete="new-password"`, like `passwords/edit`.
  - Update:
    - On success, redirect to `login_path` with "Your account is ready. Please sign in."
    - On failure, re-render with 422 and the error summary.
  - **Done when** `spec/requests/invitations_spec.rb` passes. It covers a valid token showing the form, successful acceptance followed by sign-in with the new password, a blank or mismatched password giving 422, and redirects with the alert for each of these: an expired token, a used token, a token after a resend, a deactivated user, and a garbage token.

- [x] **3. `Staff::Invite` service and invitation email.**
  - `Staff::Invite.new(name:, email_address:, role:, job_title:, can_manage_leads:, can_manage_content:, can_view_finance:, can_manage_finance:).save(invited_by:)` is an `ActiveModel` form object, not the `Result` pattern of `Staff::CreateFirstAdmin`. That way the invite form shows user and membership errors on their own fields. `save` returns true or false and exposes `user`.
  - In one transaction it:
    - builds the user with a random unguessable password (`SecureRandom.base58(32)`), which nobody is told
    - sets `invitation_sent_at` and builds the staff membership
    - records `staff.created` (metadata: role and flags) and `user.invited`, both with the inviting admin as actor
  - The invitation email is enqueued only after the transaction commits.
  - An email address that is already taken, including a client's, is a validation error ("has already been taken"). A concurrent duplicate that raises `ActiveRecord::RecordNotUnique` returns the same error.
  - `InvitationMailer.staff_invitation(user, invited_by:)`:
    - HTML and text versions in the mailer layout
    - subject "You're invited to Nodeva Digital"
    - names the inviter, links to `invitation_url(user.generate_token_for(:invitation))`, and says the link expires in 7 days
  - Add a preview in `spec/mailers/previews/`.
  - **Done when** these specs pass:
    - Service spec: it creates the user and membership with the given flags; the random password is set but does not authenticate a guessed value; both audit rows are recorded; exactly one email is enqueued; a duplicate email and a client's email both fail without writing anything; an invalid flag combination (manage finance without view finance) fails.
    - Mailer spec: the recipient, the subject, the inviter's name and the link appear in both parts, and the link opens the acceptance page.

- [x] **4. Staff list and invite form.**
  - Routes: inside `namespace :admin`, add `resources :staff_members, path: "staff", only: %i[ index new create edit update ]`.
  - `Admin::StaffMembershipPolicy`, named after the model so Pundit finds it from `[ :admin, StaffMembership ]`:
    - `index?`, `create?` and `update?` return `user.admin?`. `new?` and `edit?` follow the `ApplicationPolicy` convention.
    - `Scope#resolve` returns everything for admins and `scope.none` otherwise.
  - `Admin::StaffMembersController`:
    - Inherits `Admin::BaseController`.
    - Authorizes before any record lookup, so non-admin staff get 403 rather than 404.
    - `index` loads `policy_scope(StaffMembership).includes(:user)` ordered by the user's name.
  - The list is a stacked list that works at 375 px; tables are P3. Each row shows:
    - the name, linking to edit
    - the email address
    - the job title
    - a role badge
    - a status badge for `account_status`
    - the granted flags
  - It has an "Invite staff member" button.
  - The invite form has name, email address, job title, a role select defaulting to Staff, and four flag checkboxes. Their labels and hints come from `docs/authorization.md` §2.1, plus the hint "Administrators have every permission."
  - On success, redirect to the list with the notice "Invitation sent to <email>." On failure, re-render with 422, with the errors inline and in the summary.
  - Add `invited` (badge-info) and `deactivated` (badge-ghost) to `StatusBadgeHelper`.
  - In `layouts/admin`, add a Staff sidebar item (icon `team`) shown when `policy([:admin, StaffMembership]).index?`.
  - **Done when** `spec/requests/admin/staff_members_spec.rb` and the policy spec pass. They cover:
    - An admin sees the list and can invite.
    - Non-admin staff get 403 on index, new and create.
    - Invalid input gives 422 and creates nothing.
    - A query-count example shows the list's queries don't grow with the number of staff, and it fails without the `includes`.
    - The sidebar shows Staff to an admin but not to staff.
    - The route walk passes with the new routes.

- [x] **5. Edit role, job title and flags.**
  - `edit` and `update` load through `policy_scope`.
  - Permitted parameters: job title and the four flags, plus `role` only when `policy(record).change_role?`. `change_role?` is true for an admin acting on someone else.
  - Updating your own record ignores a submitted role. The role select is disabled, with the hint "You can't change your own role."
  - A successful save that changed anything records one `staff.permissions_changed` row in the same transaction. Its metadata is the changed attributes as `[before, after]` pairs. A save that changes nothing records no row.
  - On success, redirect to the list with the notice "Saved <name>." On failure, 422 with inline errors.
  - **Done when** the request specs pass. They cover:
    - An admin changes another member's role and flags, and the audit metadata is correct.
    - An admin's own role stays unchanged when submitted.
    - Manage finance without view finance gives 422.
    - Non-admin staff get 403 on edit and update for any record.
    - An unknown id returns 404 for an admin.

- [x] **6. Deactivate, reactivate and resend invitation.**
  - Routes, nested under `staff_members`:
    - `resource :deactivation, only: %i[ create destroy ]`, controller `Admin::StaffMembers::DeactivationsController`: POST deactivates, DELETE reactivates.
    - `resource :invitation, only: :create`, controller `Admin::StaffMembers::InvitationsController`: resend.
  - Policy:
    - `deactivate?`: admin, the target isn't you, and the target is active.
    - `reactivate?`: admin and the target is deactivated.
    - `resend_invitation?`: admin, the invitation is pending, and the target is active.
  - Deactivate calls `user.deactivate!(by: Current.user)`, which ends all of the user's sessions. Reactivate calls `reactivate!`. Resend writes a new `invitation_sent_at` (invalidating the old link), records `user.invited` with `metadata: { resent: true }`, and enqueues a new email after commit.
  - The edit page shows only the buttons the policy allows. Deactivate goes through the existing confirm dialog (`data-turbo-confirm`).
  - Each action redirects back to edit with a notice.
  - **Done when** the request specs pass. They cover:
    - Deactivation signs the target out on their next request, and their session rows are gone.
    - Reactivation lets them sign in again.
    - Deactivating yourself gives 403 and changes nothing.
    - A resend makes the old token fail and the new one work.
    - A resend for an accepted or deactivated member gives 403.
    - Non-admin staff get 403 on all three actions.

- [x] **7. End-to-end browser check and docs.**
  - A system spec covers the full path: an admin signs in, opens Staff, invites "Riley Staff" with `can_manage_content`, and sees them listed as Invited. The invitee then opens the link from the delivered email, sets a password, signs in, and lands on `/admin` without a Staff link.
  - Update the docs:
    - `docs/authorization.md` §7 gets `user.reactivated` and `user.invitation_accepted`.
    - `docs/design-system.md` §8 gets the two badge statuses.
  - **Done when** the system spec passes, the doc diffs are in place, and the full gate is green: `bundle exec rspec`, `bin/rubocop` and `bin/brakeman --no-pager`.

- [x] **8. One administrator, and F-14.**
  - Remove the role select from the invite and edit forms. `Staff::Invite` always creates `role: "staff"`; `role` is dropped from its attributes and from the permitted update parameters. Remove `change_role?` from the policy.
  - On the administrator's own edit page, show "Administrator · every permission" and only the job title field, not the flags.
  - F-14: `StaffMembership` normalizes a blank job title to nil, so saving an unchanged form records no `staff.permissions_changed` row.
  - Update `docs/authorization.md` §2 to say there is exactly one administrator, created by the rake task.
  - **Done when** the request specs show that a submitted `role: "admin"` is ignored on invite and on update, that the invite and edit forms have no role field, and that saving the full unchanged form (blank job title) records no audit row. The full gate stays green.

- [x] **9. Job roles.**
  - Add `developer`, `customer_support` and `bookkeeper` to the `StaffMembership` role enum and widen the check constraint with a new migration. `StaffMembership::ASSIGNABLE_ROLES` is `staff`, `developer`, `customer_support`, `bookkeeper`. A `staff_management` validation context refuses any change to `admin`, and `role_label` shows "Administrator" or the humanized role.
  - Bring back the role select on the invite and edit forms with those four options, defaulting to Staff, and the hint "A job label. Access comes from the permissions below." The administrator's own page keeps no role or flag fields.
  - Roles grant nothing; the four flags still decide access.
  - **Done when** request specs show that invite and edit store a chosen job role and audit role changes, that a submitted `admin` gives 422 with nothing changed, that the select lists exactly the four roles, and that the administrator can still save their own job title. The full gate stays green.

- [x] **10. Four more permission flags and role pre-ticks.**
  - New migration adds `can_access_support`, `can_manage_projects`, `can_approve_time` and `can_view_reports` (boolean, not null, default false) to `staff_memberships`. `User::STAFF_FLAGS` gains them, so `staff_can?`, `Staff::Invite`, the update parameters and the audit all cover them.
  - They are stored and editable now but open nothing until features 24, 27, 31 and 42 enforce them; each form hint says which feature switches it on. `docs/authorization.md` §2.1 records which feature enforces each one.
  - `StaffMembersHelper::STAFF_PERMISSIONS` holds each flag's label and hint, used by the forms and the list.
  - Picking a role pre-ticks `StaffMembership::ROLE_DEFAULT_FLAGS` through a `role-defaults` Stimulus controller: customer support gets support access, and bookkeeper gets view and manage finance. It only ever ticks, and roles still grant nothing.
  - **Done when** the request specs show the new flags saving on invite, the model and helper specs keep the flag lists in step, a system spec shows the role pre-ticks without clearing other ticks, and the full gate stays green.

- [x] **11. Review follow-ups (F-05, F-06, F-08, F-12, F-13, F-15 and two reviewer risks).**
  - F-15: the comments say "the staff flags"; the default-false spec reads every column in `User::STAFF_FLAGS`; drop the doubled blank line.
  - F-05: rename the password request spec groups to `/reset-password/...`, and pin the literal path in one example.
  - F-06: a new migration adds a plain index on `users.email_address`, so sign-in, forgot-password and invite lookups use it. Uniqueness stays with the `lower(email_address)` index.
  - F-08: both membership validations take a row lock on the user (`SELECT ... FOR UPDATE`) before checking the other kind of membership, so two concurrent saves serialize. No trigger, because `schema.rb` can't record one. `update_column` and `insert_all` still skip the check.
  - F-12: `User#client?` is memoized on the instance and cleared by `reload`.
  - F-13: a portal spec shows a hostile organisation name is escaped.
  - Reviewer risk, a reactivated invitee: `reactivate!` clears `invitation_sent_at` for a pending invitation, so the old link dies. The admin uses Resend invitation to send a fresh one.
  - Reviewer risk, tokens in logs: a `Rails::Rack::Logger` subclass replaces the token segment of `/invitations/...` and `/reset-password/...` with `[FILTERED]` in the "Started" line.
  - Run `bin/bundler-audit`, which needs network access.
  - **Done when** each item has a spec that fails without its change, the full gate is green, and `bin/bundler-audit` and `bin/importmap audit` report no vulnerabilities.

## Files / areas

- **Models:** `app/models/user.rb`
- **Service:** `app/services/staff/invite.rb` (new)
- **Mailer:**
  - `app/mailers/invitation_mailer.rb`
  - `app/views/invitation_mailer/staff_invitation.{html,text}.erb`
  - `spec/mailers/previews/invitation_mailer_preview.rb`
- **Public:**
  - `app/controllers/invitations_controller.rb`
  - `app/views/invitations/show.html.erb`
- **Admin controllers:**
  - `app/controllers/admin/staff_members_controller.rb`
  - `app/controllers/admin/staff_members/deactivations_controller.rb`
  - `app/controllers/admin/staff_members/invitations_controller.rb`
- **Admin views:** `app/views/admin/staff_members/{index,new,edit,_permission_fields}.html.erb`
- **Policies:** `app/policies/admin/staff_membership_policy.rb`
- **Other app files:**
  - `config/routes.rb`
  - `app/views/layouts/admin.html.erb` (sidebar)
  - `app/helpers/status_badge_helper.rb`
- **Specs:**
  - `spec/models/user_spec.rb`
  - `spec/services/staff/invite_spec.rb`
  - `spec/mailers/invitation_mailer_spec.rb`
  - `spec/requests/invitations_spec.rb`
  - `spec/requests/admin/staff_members_spec.rb`
  - `spec/requests/admin/staff_member_account_actions_spec.rb`
  - `spec/policies/admin/staff_membership_policy_spec.rb`
  - `spec/system/staff_management_spec.rb`
- **Docs:**
  - `docs/authorization.md` §7
  - `docs/design-system.md` §8

## Data / contracts

- **Migration:** `AddStaffRolesToStaffMemberships` widens `staff_memberships_role_check` to `admin`, `staff`, `developer`, `customer_support`, `bookkeeper`. Every other column already exists: `users.invitation_sent_at`, `invitation_accepted_at`, `deactivated_at`, and the `staff_memberships` role, job title and flags, including the manage-implies-view check constraint.
- **Invitation token:** Rails `generates_token_for :invitation` (signed, purpose-scoped). It expires 7 days after generation and is bound to `[invitation_sent_at, invitation_accepted_at]`, so it is single use and replaced on resend. Only active users resolve it.
- **Placeholder password:** an invited user's password is a 32-character base58 random value that is never shown, logged or mailed, so nobody can sign in before acceptance.
- **Account status** is derived, not stored: deactivated if `deactivated_at` is set, else invited if `invitation_accepted_at` is nil, else active.
- **Routes:**

| Verb | Path | Action |
|---|---|---|
| GET | `/admin/staff` | list |
| GET | `/admin/staff/new` | invite form |
| POST | `/admin/staff` | invite |
| GET | `/admin/staff/:id/edit` | edit form |
| PATCH | `/admin/staff/:id` | save changes |
| POST | `/admin/staff/:id/deactivation` | deactivate |
| DELETE | `/admin/staff/:id/deactivation` | reactivate |
| POST | `/admin/staff/:id/invitation` | resend |
| GET | `/invitations/:token` | acceptance form |
| PATCH | `/invitations/:token` | accept |

  `:id` is the `StaffMembership` id.

- **Audit metadata** never contains tokens or passwords:
  - `staff.created`: `{ role:, flags: [...] }`
  - `user.invited`: `{}`, or `{ resent: true }` for a resend
  - `staff.permissions_changed`: `{ changes: { attr => [before, after] } }`, limited to role, job title and the four flags
  - `user.deactivated`, `user.reactivated` and `user.invitation_accepted`: no metadata
- **Trusted actor:** the actor is always `Current.user`, never a request parameter. Records load only through `policy_scope(StaffMembership)`.

## Testing

- **Model:** token lifetime and invalidation, acceptance, reactivation, the reset marking acceptance, and `account_status`.
- **Service:** happy path, duplicate and client email, invalid flags, a rolled-back transaction writing nothing, and one enqueued email.
- **Mailer:** both parts, the link, and the inviter's name.
- **Policy:** each query method for an admin, staff, and self versus another member.
- **Request:** every route for an admin and for non-admin staff (403), self-protection, 422 paths, and session ending on deactivation.
- **N+1:** a query count on the staff list.
- **Route walk:** the existing spec covers the new `/admin/staff` routes automatically, for signed-out visitors, client 403 and inheritance.
- **System:** one end-to-end invite, accept and sign-in spec in headless Chrome.

## Notes for the AI

- **Wording:** follow `PasswordsController` and `passwords/edit` for the token lookup, the error rescue, and the form markup. Use plain, short copy throughout.
- **Rendering:** all user text (names, emails, job titles) renders through escaped ERB. Never use `html_safe` or `raw`.
- **Authorize before loading:** in the staff controllers, authorize the class (`authorize [ :admin, StaffMembership ]`) before loading a record, so non-admin staff always get 403. Then load the record through `policy_scope` and authorize it for the record-level checks (`change_role?`, `deactivate?`).
- **Enqueue after commit:** call `deliver_later` after the transaction block returns, not inside it.
- **Single administrator:** `Staff::CreateFirstAdmin` (with its advisory lock) is the only code that writes `role = "admin"`. No database constraint is added, because feature 5's recovery path (replacing a console-deactivated admin) needs a second admin row.
- **Error copy:** a duplicate email gives "Email address has already been taken" whether the address belongs to staff or a client.
- **No public sign-up:** the acceptance page is not a sign-up. It only works for an existing, active, invited user with a valid token.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":24404,"specSha256":"be1dab694637faf0420bc39ab69a95daa29e653d03de654e1f1db78887ab20b3","branch":"refs/heads/feature/staff-management-and-permissions","head":"8ec15e5f63cbe5ce6a4cf19512aa9215abbabcf9","baseRef":"refs/heads/main","baseCommit":"d15b07d2bc2403b9012f610c1d78a15988932e8f","sourceTree":"e1d00c87328e3ccdc92b0818f40243462c8b0977","landing":"local-merge","absentOptional":[]} -->

## Findings

### 7/F-05 [P3] closed - Password request specs are labelled with the old `/passwords` routes

**File:** spec/requests/passwords_spec.rb:44
**Found:** 2026-10-25 by /audit independent (scope: current; lens: tests)
**Why it matters:** Step 8 moved the token links to `/reset-password/:token/edit`, but the
describe blocks still read `GET /passwords/:token/edit` (line 44) and `PUT /passwords/:token`
(line 79). The examples use `edit_password_path`/`password_path`, so they really hit
`/reset-password`, but the labels misreport which routes are covered. No request spec
asserts the literal `/reset-password` path (the step 8 Done-when names request specs);
only `spec/mailers/passwords_mailer_spec.rb:23-25` pins it through the emailed link.
**Suggested fix:** Rename the two describe blocks to `GET /reset-password/:token/edit` and
`PUT /reset-password/:token`, and add `expect(edit_password_path("t")).to eq("/reset-password/t/edit")`
or a literal-path `get` to one example. No current requirement is lost.
**Resolution:** Fixed in feature 7 step 11: the groups are now `GET /reset-password/:token/edit` and `PUT /reset-password/:token`, and the first example requests the literal `/reset-password/<token>/edit` path. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current; all lenses), target 8ec15e5: `spec/requests/passwords_spec.rb:44` and `:79` carry the real route labels, and the first edit example requests the
literal `/reset-password/<token>/edit` path, so a route rename now fails it. The suite passes; no new defect.

### 7/F-06 [P3] closed - Email lookups cannot use the `lower(email_address)` index

**File:** db/migrate/20261025031101_create_users.rb:15
**Found:** 2026-10-25 by /audit independent (scope: current; lens: performance)
**Why it matters:** The only email index is the unique expression index on
`lower(email_address)`, as the spec requires. `normalizes` already lowercases the value,
but `User.active.find_by(email_address:)` and `authenticate_by` generate
`WHERE "users"."email_address" = '...'` (confirmed with `to_sql`), which a btree on
`lower(email_address)` cannot serve. Sign-in, the `session.failed` lookup and the
forgot-password request therefore scan `users`. At the current, small user count this is
negligible, so it is a follow-up candidate, not a blocker.
**Suggested fix:** When convenient, add a plain (non-unique) index on `email_address` in a
new migration, keeping the unique expression index for case-insensitive uniqueness. No
current requirement is lost.
**Resolution:** Fixed in feature 7 step 11: migration `20261026020200` adds a plain `index_users_on_email_address`; the unique `lower(email_address)` index still enforces uniqueness. `spec/models/user_spec.rb` checks EXPLAIN (with sequential scans off) names the index, and the plan falls back to a sequential scan when the index is dropped. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current; all lenses), target 8ec15e5: `db/migrate/20261026020200_add_email_address_index_to_users.rb` adds a plain
index, and `db/schema.rb` records `index_users_on_email_address` beside the unique `lower(email_address)` index.
`spec/models/user_spec.rb:404` would fail without the index, because the expression index cannot serve
`email_address = ...`. The table is small, so a non-concurrent `add_index` is fine. No new defect.

### 7/F-08 [P3] closed - ADR-024 exclusivity is a model-only check with a race window

**File:** app/models/organization_membership.rb:21, app/models/staff_membership.rb:18
**Found:** 2026-10-26 by /audit independent (scope: current; lens: security)
**Why it matters:** Both validations read and then write. Two concurrent transactions,
one creating a staff membership and one an organisation membership for the same user,
can both pass and commit. `update_column`, `insert_all` and `save(validate: false)` also
skip the check. No database constraint backs it. The spec deliberately puts the rule
only in the models, and no screen creates memberships yet (features 7 and 17), so
nothing can reach this today. `user.staff?` is checked before `client?` in `area_url`, so
a user in both states would land in `/admin`.
**Suggested fix:** When feature 7 or 17 adds write paths, lock the user row
(`user.lock!`) inside the membership-creating transaction, or add a database trigger
that rejects the second kind of membership. No current requirement is lost.
**Resolution:** Fixed in feature 7 step 11: for a saved user, both `StaffMembership#user_is_not_a_client` and `OrganizationMembership#user_is_not_staff` take `SELECT ... FOR UPDATE` on the user row inside the save transaction, then query the database (not the cached association). Two concurrent saves for one user therefore serialize, and the second sees the first. Specs check the lock comes before the check and that a membership saved after the user was loaded is seen; the lock spec fails without the lock. No trigger, because `db/schema.rb` cannot record one; `update_column`, `insert_all` and `save(validate: false)` still bypass the rule. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current; all lenses), target 8ec15e5: `app/models/staff_membership.rb:45` and
`app/models/organization_membership.rb:28` run `SELECT ... FOR UPDATE` on the user row, then a fresh `exists?`.
Validations run inside the `save` transaction, and PostgreSQL's default READ COMMITTED gives the second
statement a new snapshot, so a blocked writer sees the first writer's committed row. Both sides lock the same
row first, so there is no lock-order deadlock. The new-record branch keeps the in-memory check, which is right
for `Staff::Invite`'s unsaved user. The "loaded earlier" specs fail without the database query, and the lock-order
specs (`spec/models/staff_membership_spec.rb:126`, `spec/models/organization_membership_spec.rb:66`) fail without
the lock. Remaining limits: there is no true two-connection concurrency test, and `update_column`/`insert_all`
still bypass the check, as the spec documents. No new defect.

### 7/F-12 [P3] closed - `User#client?` is not memoized per request, so the portal repeats its membership query

**File:** app/models/user.rb:56
**Found:** 2026-10-26 by /audit independent (scope: current; lens: performance, quality)
**Why it matters:** `docs/authorization.md` §4.1 says the `User` role helpers are "memoized per
request". `staff?` and `admin?` read the `staff_membership` that `find_session_by_cookie`
preloads, but `client?` runs `active_organization_memberships.exists?` on every call. A
query-count probe on a throwaway copy showed `GET /portal` running the identical
`SELECT 1 AS one FROM "organization_memberships" ...` twice, once from
`Client::BaseController#require_client` and once from `Client::DashboardPolicy#show?`.
`organization_membership_for` also queries on every call. The count stays flat as organisations
are added, so this is not an N+1 today. But every portal policy will call these helpers, and a
per-record `organization_membership_for` in a later index would become one.
**Suggested fix:** Memoize on the instance, for example
`def client? = @client ||= active? && active_organization_memberships.exists?`, or preload
`organization_memberships` alongside `staff_membership` in `find_session_by_cookie` and answer
both helpers from the loaded records. Reset the value in `reload` if a spec depends on it. No
current requirement is lost.
**Resolution:** Fixed in feature 7 step 11: `User#client?` is memoized on the instance (false included) and cleared by `reload`. A model spec counts one query for repeated calls, and a portal request spec counts one membership `exists?` query per request; both fail without the memo. `organization_membership_for` is unchanged. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current; all lenses), target 8ec15e5: `app/models/user.rb:103` memoizes `true` and `false`
(it tests `@client.nil?`, not truthiness), and `reload(...)` at `:105` clears it and forwards every argument.
One portal request calls `client?` from `Authentication` (line 72), `Client::BaseController` (line 14) and
`Client::DashboardPolicy`, so `spec/requests/client/dashboards_spec.rb:35` (one query) and
`spec/models/user_spec.rb:388` (two queries across a reload) both fail without the memo. Sessions load a fresh
`User` per request, so the memo cannot leak between requests. Residual: a long-lived instance that is
deactivated or gains a membership in place keeps the old answer until `reload`. No current code path does
this; it is noted under Remaining risk in the receipt. No new defect.

### 7/F-13 [P3] closed - No spec covers escaping of organisation names in the portal

**File:** spec/requests/client/dashboards_spec.rb:12, app/views/client/dashboards/show.html.erb:7
**Found:** 2026-10-26 by /audit independent (scope: current; lens: tests, security)
**Why it matters:** The spec's Notes require user and organisation names to render only through
ERB escaping. `spec/requests/admin/dashboards_spec.rb` checks a hostile user name, but nothing
checks the organisation names that the portal joins with `to_sentence`. The view is safe
today: a throwaway probe with `<script>` and `<i>` names showed them escaped. But a later change
to `safe_join`, `raw`, `html_safe` or a helper that returns a `SafeBuffer` would ship unnoticed.
Organisation names will be client-editable from feature 17.
**Suggested fix:** Add one example to `spec/requests/client/dashboards_spec.rb` that names an
organisation `<script>alert(1)</script>` and expects the escaped text and not the raw tag,
mirroring the admin example. No current requirement is lost.
**Resolution:** Fixed in feature 7 step 11: `spec/requests/client/dashboards_spec.rb` names an organisation `<script>alert(1)</script> Ltd` and expects the escaped text and no raw tag. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current; all lenses), target 8ec15e5: `spec/requests/client/dashboards_spec.rb:24` asserts both the escaped
`&lt;script&gt;` text and the absence of the raw tag, so it would fail if the view used `raw` or `html_safe`. No new defect.

### 7/F-14 [P2] closed - Saving an unchanged edit form records a spurious `staff.permissions_changed` row

**File:** app/controllers/admin/staff_members_controller.rb:53, app/views/admin/staff_members/_permission_fields.html.erb:3, spec/requests/admin/staff_members_spec.rb:127
**Found:** 2026-10-26 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** The edit form always submits `job_title` as a text field, so a member whose
`job_title` is `nil` (the first administrator from `nodeva:create_admin`, seeded staff, and every
factory member) sends `""`. Active Record treats `nil -> ""` as a change, so `save_with_audit`
records a `staff.permissions_changed` row with `{ "changes" => { "job_title" => [nil, ""] } }` and
stores `""` in place of `nil`, even though the admin changed nothing. A test-env probe confirmed
`changes.slice(*AUDITED_ATTRIBUTES)` returns `{"job_title" => [nil, ""]}` for an untouched
submission. This breaks the spec contract "A save that changes nothing records no row" and adds
noise to the audit log. The spec at line 127 only submits `can_manage_leads`, so it does not
exercise the real form payload and passes anyway. `Staff::Invite` also stores `""` for a blank
job title, so the column holds both `nil` and `""` for "no job title".
**Suggested fix:** Add `normalizes :job_title, with: ->(value) { value.strip.presence }` to
`StaffMembership` (normalizers skip `nil`), so blank input becomes `nil` on both invite and edit.
Extend the "records nothing" example to submit the full unchanged form, including
`job_title: ""` and every flag. No current requirement is lost.
**Resolution:** Fixed in feature 7 step 8: `StaffMembership` normalizes a blank job title to nil, and a request spec submits the full unchanged edit form (blank job title) and expects no audit row; it fails when the normalizer is removed. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current; all lenses), target 77737c2: re-reviewed
`app/models/staff_membership.rb:21` (`normalizes :job_title, with: ->(title) { title.strip.presence }`),
which turns `""` and whitespace into nil on assignment for both `Staff::Invite` and the edit form, so
`changes.slice(*AUDITED_ATTRIBUTES)` in `Admin::StaffMembersController#save_with_audit` is empty for an
untouched submission. `spec/requests/admin/staff_members_spec.rb:161` scrapes the real edit form
(hidden and checked inputs, `job_title: ""`) and expects no `AuditLog` row and a nil job title;
`spec/models/staff_membership_spec.rb:71` covers the normalizer. The repair introduced no new defect.

### 7/F-15 [P3] closed - Comments and a model spec still describe four staff flags after step 10 added four more

**File:** app/models/staff_membership.rb:4, db/migrate/20261026020000_add_staff_roles_to_staff_memberships.rb:1, spec/models/staff_membership_spec.rb:22
**Found:** 2026-10-26 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** Step 10 grew `User::STAFF_FLAGS` to eight, but the `StaffMembership` role comment
and the role migration comment still say "access comes from the four flags", which now misleads a
reader about which flags exist. `spec/models/staff_membership_spec.rb:22` ("defaults every capability
flag to false") lists only the original four columns by name, so it would not notice a new flag
losing its `default: false`. `app/models/staff_membership.rb:19-20` also has a doubled blank line.
None of this changes behaviour today: the schema has the defaults, and the helper and model specs
keep the flag lists in step.
**Suggested fix:** Say "the staff flags" (or "the flags in `User::STAFF_FLAGS`") in both comments;
the migration is not merged yet, so it can still be edited. Change the default spec to
`membership.attributes.values_at(*User::STAFF_FLAGS.map { "can_#{it}" })`. Drop the extra blank line.
No current requirement is lost.
**Resolution:** Fixed in feature 7 step 11: both comments now say "the staff flags", the default-false spec reads every `User::STAFF_FLAGS` column, and the doubled blank line is gone. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current; all lenses), target 8ec15e5: `app/models/staff_membership.rb:4` and the role migration comment now say
"the staff flags". No "four flags" wording is left in `app`, `db`, `spec`, `docs` or `config`.
`spec/models/staff_membership_spec.rb:22` reads every `User::STAFF_FLAGS` column, and the models have no doubled
blank lines. No new defect.

## Independent review

**Status:** passed
**Target commit:** 8ec15e5f63cbe5ce6a4cf19512aa9215abbabcf9
**Base commit:** d15b07d2bc2403b9012f610c1d78a15988932e8f
**Base ref:** main
**Spec hash:** be1dab694637faf0420bc39ab69a95daa29e653d03de654e1f1db78887ab20b3
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-26T00:00:41Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-26T00:03:44Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `d15b07d2bc2403b9012f610c1d78a15988932e8f..8ec15e5f63cbe5ce6a4cf19512aa9215abbabcf9` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `bundle exec rspec`: pass (444 examples, 0 failures, including headless Chrome system specs; no focused or skipped examples)
- `bin/rubocop`: pass (137 files inspected, no offenses detected)
- `bin/brakeman --no-pager`: pass (0 security warnings, 0 errors)
- `bin/bundler-audit`: unavailable (needs network access; not run without approval)
- `bin/importmap audit`: unavailable (needs network access; not run without approval)

## Evidence

- Freshness: `HEAD` = target, `git merge-base main HEAD` = base, the spec SHA-256 matches, and only `blueprint/context/review.md` and `blueprint/context/findings.md` differ from the target.
- Reviewed the full 48-file delta: controllers, policy, `Staff::Invite`, the mailer and views, the `role-defaults` Stimulus controller, routes, the initializer, three migrations against `db/schema.rb`, docs, and every new or changed spec.
- Authorization: every staff controller authorizes the class before lookup, then loads through `policy_scope` and authorizes the record. Permitted params never include `user_id`; the admin's own record permits only `job_title`; `admin` is refused in the `staff_management` context. The actor is always `Current.user`.
- Invitation token: `generates_token_for` is bound to `[invitation_sent_at, invitation_accepted_at]` and resolved only through `User.active`. Its rescue matches `PasswordsController`. `:token` is in `filter_parameters`. Audit metadata carries no token or password.
- Logger swap: a production-env runner showed `TokenPathFilteringLogger` args `[[:request_id]]` (equal to Rails 8.1.4 `default_middleware_stack` `config.log_tags`), with `Rails::Rack::Logger` gone. A tagged logger printed `[rid-1] Started GET "/invitations/[FILTERED]..."` and `"/reset-password/[FILTERED]/edit"`.
- ADR-024 locks: `SELECT ... FOR UPDATE` on the user row runs inside the save transaction before a fresh `exists?`. Both sides lock the same row first.
- `reactivate!` nils `invitation_sent_at` only while the invite is pending, which kills the old token. Its spec fails without the change.
- After-commit email: `deliver_later` runs outside the transaction in `Staff::Invite` and the resend controller, and a spec checks the open-transaction count. The staff list query count is constant via `joins` + `preload`.
- Every user-supplied string renders through escaped ERB, with no `raw` or `html_safe`. The ROLE_DEFAULT_FLAGS JSON is attribute-escaped.

## Findings

- F-05, F-06, F-08, F-12, F-13, F-15: closed (repairs re-reviewed at 8ec15e5; no new defect)
- F-14: already closed
- F-16 [P3] open: no spec pins the request logger to the configured log tags
- No P0 or P1 finding is open or fixed

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run (network), so step 11's "Done when" clause for them is unproven in this review.
- The ADR-024 lock is proven by statement order, not by a real two-connection race. `update_column`, `insert_all` and `save(validate: false)` still bypass it.
- `User#client?` stays memoized on a long-lived instance that is deactivated or gains a membership in place, until `reload`. No current code path does this, but feature 17 write paths should keep it in mind.
- A swap that dropped the log tags would go unnoticed by the suite (F-16).

## Try it now

1. Run `bin/rails db:migrate` (three new migrations) and `bin/rails db:seed`, then `bin/dev`.
2. Sign in at http://localhost:3000/login as `admin@example.test` / `development-only-password` and click **Staff**. Avery Admin is listed as Administrator, Active, "Every permission".
3. Click **Invite staff member**. The Role list offers Staff, Developer, Customer support and Bookkeeper, with no Administrator option. Choose **Bookkeeper**: View finance and Manage finance tick themselves. Choose **Customer support**: Support access ticks too, and nothing is unticked.
4. Enter "Riley Staff" and `riley@example.test`, then click **Send invitation**. Riley is listed as Customer support, **Invited**.
5. Open the newest file in `tmp/mails/` and visit its `/invitations/…` link. In the `bin/dev` log the request line shows `/invitations/[FILTERED]`. Set the password `riley-password-1`, then sign in as Riley. You land on `/admin` with no Staff link.
6. Sign back in as the admin and open your own entry. It shows "Administrator · every permission", only the Job title field, and no Deactivate button.
7. Open Sam Staff and click **Save changes** without editing. No audit row is added. Then click **Deactivate**, confirm, and **Reactivate**.
