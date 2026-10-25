# Feature: Authentication and audit log

**From build-plan:** feature 5
**Build attempt:** 1
**Branch:** feature/authentication-and-audit-log
**Status:** verified

## Goal

Add invitation-only email and password sign-in using the Rails 8.1
authentication generator. This feature also covers inactivity and absolute
session expiry, blocking deactivated users, a generic password reset, the
`StaffMembership` model with role helpers, the `nodeva:create_admin` console
task, fictional development seeds, and an append-only `AuditLog` that records
security events (P1-05, P1-06, P1-15).

## In scope

- `bin/rails generate authentication` output (User, Session, Current,
  `Authentication` concern, `SessionsController`, `PasswordsController`,
  `PasswordsMailer`, routes `resource :session` and `resources :passwords,
  param: :token`), with `bcrypt` uncommented in the Gemfile.
- `users` and `sessions` tables with the full columns from
  `docs/database-schema.md` §2. MFA columns are created now and stay unused
  until feature 8.
- `staff_memberships` table and model, plus `User` role helpers.
- `audit_logs` table, `AuditLog` model and `AuditLog.record!`, with request
  context taken from `Current`.
- Session expiry: inactivity limit by actor, a 30-day absolute limit, and
  `last_active_at` updated at most once per minute.
- Deactivated users cannot sign in, cannot request or use a password reset,
  and any session they still hold is ended on the next request.
- `User#deactivate!(by:)` as a model method. Feature 7 adds the UI for it.
- Generic sign-in and password-reset responses that never reveal whether an
  account exists or is deactivated.
- A password reset ends all of that user's sessions.
- Audit events: `session.created`, `session.failed`, `session.revoked`,
  `password.reset`, `user.deactivated`, and `staff.created` from the
  first-admin task.
- `bin/rails nodeva:create_admin` and development-only fictional seeds.
- Sign-in and password views restyled in the `auth` layout with
  `NodevaFormBuilder` and the existing components.
- Mail delivery in development writes to files so the reset email can be read
  locally, plus a `PasswordsMailer` preview.

## Out of scope

- Pundit, `/admin` and `/portal` areas, base controllers, post-sign-in routing
  by actor and safe return-to handling (feature 6, P1-10/P1-14). After sign-in,
  users go to the generator's `after_authentication_url` (the stored return-to
  URL or `root_url`).
- `ClientOrganization`, `OrganizationMembership`, the staff/client exclusivity
  rule (ADR-024) and the shared spec world (feature 6, P1-07).
- `audit_logs.client_organization_id` (added with its FK in feature 6) and
  `audit_logs.project_id` (P4). Neither is created now, so no `*_id` column
  exists without a real foreign key.
- Staff invitations, invitation acceptance (`/invitations/:token`), the
  `generates_token_for :invitation` token and the `user.invited` event, plus
  staff edit, deactivate and reactivate UI (feature 7).
- Administrator MFA, `/mfa/challenge` and the `mfa.*` events (feature 8).
- Account settings, session list and revoke UI, `SessionCleanupJob` and the
  Action Cable connection (feature 9). The generator must not be allowed to
  create `app/channels/` here (check in step 1).
- The audit log viewer (feature 44) and Resend (feature 16).
- The coding-standards Authentication section update (P1-21).

## Build loop

`workflow.stepReview` is `feature`: build all steps, then present one review
packet. `workflow.checkpointCommits` is `disabled`: no commits between steps.
`/complete` creates the single feature commit. Run `bundle exec rspec` after
each step. Tests are a gate for every logic-bearing step.

## Build steps

- [x] **1. Generator, users and sessions schema.** Uncomment `bcrypt` and run
  `bin/rails generate authentication`. Before migrating, edit the generated
  migrations so that:
  - `users` has every column from `database-schema.md` §2: `name` (`null:
    false`), `time_zone` (`null: false`, default `"Pacific/Auckland"`),
    `invitation_sent_at`, `invitation_accepted_at`, `last_sign_in_at` and
    `deactivated_at`. It has a unique index on `lower(email_address)` instead
    of the plain column index.
  - `sessions` has `last_active_at` (`null: false`), `mfa_code_digest`,
    `mfa_code_sent_at`, `mfa_code_attempts` (`null: false`, default 0) and
    `mfa_verified_at`, an FK to users with `on_delete: :cascade`, and an index
    on `(user_id, last_active_at)`.
  - Both tables get UUID keys from `config/initializers/generators.rb`.

  Remove any generated `test/` files or fixtures, and do not create or keep
  `app/channels/`. Add `allow_unauthenticated_access` to `PagesController`,
  `Dev::LayoutPreviewsController` and `Admin::StyleguidesController` so the
  existing public pages and local-only tools keep working. Add `User`
  validations: `name` present, `time_zone` included in
  `ActiveSupport::TimeZone` names, email format plus case-insensitive
  uniqueness alongside the existing `normalizes`, and `password` length of at
  least `User::MINIMUM_PASSWORD_LENGTH` (8, `allow_nil: true` so updates
  without a password still validate). Add `user` and `session`
  factories with `example.test` addresses.
  *Done when* `bin/rails db:migrate` produces the schema above, `GET /session`
  renders the sign-in form, the existing 155 examples still pass, and the new
  `spec/models/user_spec.rb` (normalization, validations, uniqueness
  regardless of case, a 7-character password rejected and an 8-character one
  accepted) passes.

- [x] **2. Staff memberships and role helpers.** Create the
  `staff_memberships` migration and model:
  - `user_id` with a unique index and FK.
  - `role` as a string with a check constraint `IN ('admin','staff')`, mapped
    with `enum :role, ..., validate: true`.
  - `job_title`, the four `can_*` booleans (`null: false`, default false) and
    `deactivated_at`.
  - A database check constraint `NOT can_manage_finance OR can_view_finance`,
    with a matching model validation.

  Add `User.active` (not deactivated), `User#deactivated?`, `has_one
  :staff_membership`, and `User#staff_member?`/`#admin?`. Both helpers are
  true only when the user and the membership are both active, and `#admin?`
  also needs `role == "admin"`. Add a `staff_membership` factory and `:admin`
  and `:staff` user traits.
  *Done when* `spec/models/staff_membership_spec.rb` and the role-helper cases
  in `user_spec.rb` pass. Those cases cover enum validation, the finance check
  at both model and DB level, uniqueness per user, and helpers that return
  false for a deactivated user or a deactivated membership.

- [x] **3. Audit log.** Create the `audit_logs` migration with the
  `database-schema.md` columns except `client_organization_id` and
  `project_id` (see Out of scope):
  - `actor_id` (FK to users, nullable), `actor_label` (check `IN
    ('user','system','stripe','resend')`).
  - `action`, polymorphic `auditable` (uuid), and `visibility` (check `IN
    ('internal','client')`, default `internal`).
  - `metadata jsonb` (`null: false`, default `{}`), `ip_address inet`,
    `user_agent` and `request_id`.
  - `created_at` only.
  - Indexes `(auditable_type, auditable_id, created_at)`, `(actor_id,
    created_at)` and `(action)`.

  The `AuditLog` model is `readonly?` once persisted. `AuditLog.record!(action:,
  actor: nil, auditable: nil, metadata: {}, visibility: "internal")` sets
  `actor_label` to `user` when an actor is given and `system` otherwise. It
  fills `ip_address`, `user_agent` and `request_id` from `Current`. Add those
  three attributes to `Current`, and set them in a `before_action` in the
  `Authentication` concern from `request.remote_ip`, `request.user_agent` and
  `request.request_id`.
  *Done when* `spec/models/audit_log_spec.rb` passes. It covers `record!` with
  and without an actor, request context copied from `Current`, invalid
  `actor_label`/`visibility` rejected, and update and destroy of a persisted
  row raising `ActiveRecord::ReadOnlyRecord`.

- [x] **4. Sign-in, sign-out, expiry and deactivation.** In the
  `Authentication` concern and `SessionsController`:
  - Sign-in looks up only `User.active`. On success it sets `last_sign_in_at`,
    creates the session with `last_active_at: Time.current`, and records
    `session.created`.
  - A wrong password, unknown email or deactivated user re-renders `new` with
    `:unprocessable_content`. The page shows one inline alert component with
    "Try another email address or password." and keeps the email but not the
    password. It records `session.failed` with `metadata: { reason:
    "invalid_credentials" }`, auditable set to the matching user when the email
    belongs to an account, and never the submitted email or password.
  - Keep the generator's `rate_limit to: 10, within: 3.minutes, only: :create`.
  - On every authenticated request, `resume_session` ends a session that has
    expired or whose user is deactivated. It destroys the row, records
    `session.revoked` with `metadata: { reason: "expired" }` or `{ reason:
    "deactivated" }`, and redirects to sign-in with "Your session has ended.
    Please sign in again." Otherwise it updates `last_active_at` only when it
    is older than one minute.
  - Expiry goes in `Session#expired?`. It is true when `last_active_at` is
    older than 12 hours for `user.admin?` or 14 days for anyone else, or when
    `created_at` is older than 30 days. The limits are named constants on
    `Session` (see Decisions).
  - Sign-out destroys the session, records `session.revoked` with `{ reason:
    "signed_out" }`, and redirects to sign-in with a notice.
  - Restyle `sessions/new` in the `auth` layout with `NodevaFormBuilder`
    (labelled email and password fields with `autocomplete` values), a
    "Forgot password?" link, and no sign-up link.

  *Done when* `spec/models/session_spec.rb` covers expiry at each boundary for
  admin, staff and plain users. `spec/requests/sessions_spec.rb` must also
  pass, covering:
  - Sign in, sign out, and identical generic failures for a wrong password,
    an unknown email and a deactivated user.
  - The rate limit returning the "Try again later." redirect on the eleventh
    attempt. The test cache store is `:null_store`, so the step must give
    `rate_limit` a working store in specs; choose the approach in the step and
    record it.
  - Inactivity and absolute expiry, a deactivated user's existing session
    being ended, `last_active_at` throttling, and every audit row above.

  `spec/system/authentication_spec.rb` signs in through the browser and signs
  out.

- [x] **5. Password reset.**
  - `PasswordsController#create` looks up only `User.active` and always
    redirects with the generator's generic notice. No email is sent for an
    unknown or deactivated address.
  - `edit`/`update` treat a token for a deactivated user as invalid,
    redirecting to `new_password_path` with "Password reset link is invalid
    or has expired."
  - A successful update destroys all of the user's sessions, records
    `password.reset` (actor and auditable are the user), and redirects to
    sign-in with a notice.
  - A blank, too short (under 8 characters) or mismatched password re-renders
    `edit` with `:unprocessable_content`, and the form builder's error summary
    is linked to the fields.
  - Keep any `rate_limit` the generator adds to `create`.
  - Restyle both views and the mailer templates on the existing `mailer`
    layouts.
  - Set `config.action_mailer.delivery_method = :file` in `development.rb`,
    and add a `PasswordsMailer` preview under the configured preview path
    (confirm the path Rails loads with RSpec in this step).

  *Done when* `spec/requests/passwords_spec.rb` (generic responses, no mail for
  unknown or deactivated users, invalid and expired token, mismatch errors,
  too-short password rejected, sessions destroyed, audit row) and `spec/mailers/passwords_mailer_spec.rb`
  (recipient and a reset link with the token) pass.

- [x] **6. Deactivation, first admin and seeds.**
  - `User#deactivate!(by:)` sets `deactivated_at`, destroys all sessions and
    records `user.deactivated` (actor `by`, auditable the user), all in one
    transaction. A second call is a no-op.
  - `Staff::CreateFirstAdmin.call(name:, email_address:, password:)` returns
    `Data.define(:success?, :record, :errors)`. In a transaction it refuses
    when any active admin exists. Otherwise it creates the user with
    `invitation_accepted_at: Time.current` and a `role: "admin"` membership,
    and records `staff.created` with actor `nil` (`system`).
  - `lib/tasks/nodeva.rake` defines `nodeva:create_admin`. It prompts for
    name, email, and password plus confirmation (no echo, using `io/console`),
    calls the service, and prints errors or success. It exits non-zero on
    refusal or failure.
  - `db/seeds.rb` returns unless `Rails.env.development?`, then idempotently
    creates one admin and one staff user on `example.test` with a documented
    development-only password.

  *Done when* `user_spec.rb` covers `deactivate!` (sessions gone, audit row,
  idempotent), `spec/services/staff/create_first_admin_spec.rb` covers
  creation, refusal when an admin exists, validation errors and the audit row,
  `bin/rails db:seed` in development is safe to run twice, and the final
  Verify gate below passes.

- [x] **7. Review repairs (F-01, F-02, F-03 and reviewer risks).**
  - F-01: the password reset saves the password, destroys every session and
    records `password.reset` in one transaction. A failed audit or session
    delete rolls the password change back.
  - F-02: `sessions_spec.rb` proves that an authenticated request refreshes
    `last_active_at` only after a minute, and that activity on day 13 keeps the
    session alive on day 15.
  - F-03: sign-in passes scalar strings to `authenticate_by`. A missing or
    non-scalar email or password gets the generic 422 failure and a
    `session.failed` row instead of a 500.
  - `Staff::CreateFirstAdmin` takes a transaction-scoped PostgreSQL advisory
    lock before checking for an existing administrator, so two simultaneous
    runs cannot both create one.
  - `ApplicationMailer` sends from `ENV["MAIL_FROM"]`
    (`docs/integrations.md` §1). Dev and test default to
    `Nodeva Digital <hello@example.test>`. Production refuses to boot without
    it, following the existing `APP_HOST` check (skipped for the
    `SECRET_KEY_BASE_DUMMY` asset build).
  - Run `bin/bundler-audit` and `bin/importmap audit`.

  *Done when* new request specs for F-01 to F-03, a service spec for the lock
  and a mailer spec for the sender pass, both audits pass, and the final
  Verify gate passes.

- [x] **8. Sign-in at /login, and F-04.** Requested by the product owner on
  2026-10-25.
  - Sign-in is `GET /login` (`login_path`) and posts to `POST /login`.
  - Sign-out is `DELETE /logout` (`logout_path`).
  - No redirects from the generator paths: they never shipped.
  - Every redirect, link, form and spec uses the new helpers.
  - The `create` rate limit is unchanged.
  - Requesting a reset is `GET`/`POST /forgot-password`
    (`forgot_password_path`). The emailed token links are
    `/reset-password/:token/edit` (helpers `edit_password_path` and
    `password_path` unchanged). Requested on
    2026-10-25.
  - F-04: `request_authentication` stores the return-to URL only for GET
    (and HEAD) requests, so an expired session ended by a non-GET request (such as
    sign-out) returns to `root_url` after sign-in.
  - Update the authentication routes in `docs/architecture.md` §2 and
    `blueprint/context/project-overview.md` UI/UX.

  *Done when* the request specs cover `GET /login`, `POST /login`,
  `/forgot-password`, the `/reset-password` token link, and an expired session's sign-out leading to
  `root_url` after sign-in. The browser spec signs in at `/login`, and the
  final Verify gate passes.

## Files / areas

- `Gemfile`, `Gemfile.lock` (`bcrypt`)
- `db/migrate/*_create_users.rb`, `*_create_sessions.rb`,
  `*_create_staff_memberships.rb`, `*_create_audit_logs.rb`, `db/schema.rb`
- `app/models/user.rb`, `session.rb`, `current.rb`, `staff_membership.rb`,
  `audit_log.rb`
- `app/controllers/concerns/authentication.rb`, `sessions_controller.rb`,
  `passwords_controller.rb`, `application_controller.rb` (generator include),
  `pages_controller.rb`, `dev/layout_previews_controller.rb`,
  `admin/styleguides_controller.rb`
- `app/mailers/passwords_mailer.rb`, `app/views/passwords_mailer/*`
- `app/views/sessions/new.html.erb`, `app/views/passwords/new.html.erb`,
  `edit.html.erb`
- `app/services/staff/create_first_admin.rb`, `lib/tasks/nodeva.rake`,
  `db/seeds.rb`
- `config/routes.rb`, `config/environments/development.rb`
- `docs/authorization.md` §6 and the `docs/architecture.md` session-theft
  risk row (expiry values marked as decided)
- `spec/factories/`, `spec/models/`, `spec/requests/`, `spec/mailers/`,
  `spec/services/staff/`, `spec/system/authentication_spec.rb`

## Data / contracts

- **Tables:** `users`, `sessions`, `staff_memberships` and `audit_logs` follow
  `docs/database-schema.md` §2, with the deferred `audit_logs` columns noted
  above. All tables use UUID keys. Enums are strings with check constraints.
  `audit_logs` has no `updated_at`.
- **Session cookie:** keep the generator's signed permanent `session_id` cookie
  with `httponly: true, same_site: :lax`. `secure` comes from the existing
  `config.force_ssl = true` in production.
- **Expiry:** inactivity is 12 hours for an active admin and 14 days for
  everyone else. The absolute limit is 30 days from `sessions.created_at`.
  `last_active_at` is written at most once per minute.
- **Audit event shapes:** every event has `actor_label` `user` unless noted.
  None stores an email address, password or token.

  | Action | Actor | Auditable | Metadata |
  |---|---|---|---|
  | `session.created` | user | user | `{ session_id }` |
  | `session.failed` | nil | matching user or nil | `{ reason: "invalid_credentials" }` |
  | `session.revoked` | user | user | `{ session_id, reason: "signed_out" \| "expired" \| "deactivated" }` |
  | `password.reset` | user | user | `{}` |
  | `user.deactivated` | `by` | user | `{}` |
  | `staff.created` | nil (`system`) | user | `{ role: "admin" }` |

  `session.failed` is written with `actor_label: "user"` even though the actor
  is nil, because the attempt comes from a person. The check constraint allows
  this.
- **Generic messages:**
  - Sign-in failure: "Try another email address or password."
  - Rate limit: "Try again later."
  - Ended session: "Your session has ended. Please sign in again."
  - Reset request: the generator's notice. It is sent whether or not the
    account exists.

## Testing

Use the configured RSpec suite: model specs (`user`, `session`,
`staff_membership`, `audit_log`), request specs (`sessions`, `passwords`), a
mailer spec, a service spec, and one system spec for browser sign-in and
sign-out. Use `travel_to` (from `spec/support/time_helpers.rb`) for the expiry
and throttle boundaries.

Final gate:

- `bundle exec rspec`
- `bin/rubocop`
- `bin/brakeman --no-pager`

## Notes for the AI

- Run the generator first and inspect its exact Rails 8.1 output before you
  edit. Keep its structure and naming, and change only what this spec
  requires.
- If the generator's `rspec` hook writes specs or fixtures, convert them to
  FactoryBot or delete them. The project does not use fixtures.
- Find users by email with `User.active.find_by(email_address:)` after
  normalization, and keep the lowercase expression index.
- Render user-supplied values (name, email) only through normal ERB escaping.
  Never use `html_safe` or `raw`.
- `AuditLog.record!` raises on failure. Call it inside the same transaction as
  the change it records wherever a transaction exists.
- Keep controllers thin. Expiry goes in `Session`, deactivation in `User`, and
  the multi-record first-admin workflow in the service.
- Do not add gems beyond `bcrypt`.

## Decisions

Confirmed by the product owner on 2026-10-25:

1. **Session expiry values.** The `docs/authorization.md` §6 proposal is
   confirmed: 14 days of inactivity for staff and clients, 12 hours for
   administrators, and an absolute maximum of 30 days. Update the "Proposal ...
   (confirm in P1)" wording in `docs/authorization.md` §6 and the matching
   `docs/architecture.md` risk row to state these as decided.
2. **Minimum password length.** 8 characters, with bcrypt's 72-byte maximum
   from `has_secure_password`. Defined as `User::MINIMUM_PASSWORD_LENGTH` and
   applied to the password reset form and the first-admin task.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":20754,"specSha256":"93dd23a61b38ac1bfffb366534de831d446479588d2abaf203bce5479bbeaf3a","branch":"refs/heads/feature/authentication-and-audit-log","head":"e85b2d409ebf614d5d01a17f52f590a7bbca598f","baseRef":"refs/heads/main","baseCommit":"1bec3cc62665b93f7c47e9fa00eaae64ff7648bd","sourceTree":"86fab970c81c31c3b85a1b3a45d4dd79f1ca2e3d","landing":"local-merge","absentOptional":[]} -->

## Findings

### 5/F-01 [P2] closed - Password reset saves the password outside the session-ending transaction

**File:** app/controllers/passwords_controller.rb:28
**Found:** 2026-10-25 by /audit independent (scope: current; lens: quality, security)
**Why it matters:** `@user.save(context: :password_reset)` commits on its own. Only
`sessions.destroy_all` and `AuditLog.record!` share the transaction that follows
(lines 29-32). If the audit insert or a session delete raises, the new password is
already committed. The user's existing sessions then survive and no `password.reset`
row is written, and the request returns a 500. The spec requires that a reset ends
all sessions and that `AuditLog.record!` runs "inside the same transaction as the
change it records wherever a transaction exists".
**Suggested fix:** Run the save, `sessions.destroy_all` and `AuditLog.record!` in
one `User.transaction` block. Branch on the save result inside it, or move the
three steps into a small `User#reset_password!` that returns false on validation
failure. No current requirement is lost.
**Resolution:** `User#reset_password` saves the password, destroys sessions and records `password.reset` in one transaction; the controller calls it. Covered by the `User#reset_password` model specs, including a rollback when `AuditLog.record!` raises.
Closed 2026-10-25 by /audit independent (target 95a80e1): `app/models/user.rb:24-35` runs `save(context: :password_reset)`, `sessions.destroy_all` and `AuditLog.record!` inside one `transaction`, returning false on validation failure; `PasswordsController#update` (line 28) only calls it. The rollback spec is meaningful because transactional tests open a non-joinable transaction, so the model transaction is a real savepoint. No new defect found.

### 5/F-02 [P2] closed - No request spec proves an authenticated request refreshes or throttles last_active_at

**File:** spec/requests/sessions_spec.rb:96
**Found:** 2026-10-25 by /audit independent (scope: current; lens: tests)
**Why it matters:** The spec's step 4 Done-when requires `sessions_spec.rb` to cover
`last_active_at` throttling. Only `spec/models/session_spec.rb` calls
`Session#record_activity` directly. No request spec checks that a request through
`Authentication#find_session_by_cookie` (app/controllers/concerns/authentication.rb:52)
moves `last_active_at` forward, or that a second request within a minute does not.
Deleting the `session.record_activity` call would leave all 227 examples green
while every session expired 14 days (or 12 hours) after sign-in, however active
it was. The sliding-inactivity window is untested at the boundary it depends on.
**Suggested fix:** In the "an existing session" block, add one request example.
Travel 30 seconds and make an authenticated request, then expect `last_active_at`
unchanged. Travel past a minute and make another, then expect it equal to
`Time.current`. Optionally add a case where activity at day 13 keeps the session
alive at day 15.
**Resolution:** Added request specs in `sessions_spec.rb` for the one-minute refresh throttle and for day-13 activity keeping the session alive on day 15. Both fail when `session.record_activity` is removed.
Closed 2026-10-25 by /audit independent (target 95a80e1): `spec/requests/sessions_spec.rb:746-768` drive real requests through `Authentication#find_session_by_cookie`. The 30-second case fails if the throttle is removed, the 61-second case and the day-13/day-15 case fail if `record_activity` is removed (the day-15 assertion checks the rendered "Sign out" button). Suite green (239 examples).

### 5/F-03 [P3] closed - Sign-in with a missing email or password parameter raises a 500

**File:** app/controllers/sessions_controller.rb:13
**Found:** 2026-10-25 by /audit independent (scope: current; lens: quality, security)
**Why it matters:** `User.active.authenticate_by(params.permit(:email_address, :password))`
raises `ArgumentError` when either key is absent, or when it is non-scalar and
`permit` drops it (confirmed against the installed Active Record
`authenticate_by`). A crafted POST then gets a 500 instead of the generic failure
response, and no `session.failed` row is written. This is not an account-enumeration
leak, because the outcome does not depend on the account. It is generator behavior
the spec kept, but it bypasses the audited failure path.
**Suggested fix:** Pass scalar strings, for example
`authenticate_by(email_address: params[:email_address].to_s, password: params[:password].to_s)`.
Blank values then return nil and fall through to the generic failure. Reuse the
same string for the `session.failed` lookup. No current requirement is lost.
**Resolution:** `SessionsController#create` passes scalar strings (`string_param`) to `authenticate_by`. Missing and non-scalar params now get the generic 422 and a `session.failed` row (three new request specs).
Closed 2026-10-25 by /audit independent (target 95a80e1): `SessionsController#string_param` (lines 33-36) maps missing, array and hash values to "" before `authenticate_by`, which then returns nil and takes the audited generic failure path; the same string is reused for the `session.failed` lookup. Specs at `sessions_spec.rb:687-708` cover missing email, missing password and a hash email. No new defect found.

### 5/F-04 [P3] closed - An expired session on a non-GET request stores a return-to URL that 404s after sign-in

**File:** app/controllers/concerns/authentication.rb:59
**Found:** 2026-10-25 by /audit independent (scope: current; lens: quality)
**Why it matters:** `request_authentication` saves `request.url` as the return-to for
every request method. When a session has expired, the next request ends it. If that
request is not a GET, the saved URL cannot be loaded. The new footer "Sign out"
button is one example: it sends `DELETE /session`. An administrator who leaves a page
open for more than 12 hours and then clicks Sign out is sent to sign-in with "Your
session has ended". After signing in, `after_authentication_url` redirects them to
`GET /session`, which has no route (`recognize_path` raises
`ActionController::RoutingError`), so they see a 404. The generator does the same,
and the spec defers safe return-to handling to feature 6 (P1-14). The flow is still
reachable through this feature's own sign-out button.
**Suggested fix:** In `request_authentication`, store the return-to only when
`request.get?` (otherwise leave it unset so `root_url` is used). Or carry this into
feature 6's safe return-to work. No current requirement is lost.
**Resolution:** `request_authentication` stores the return-to URL only for GET or HEAD requests. A request spec ends an expired session with `DELETE /session`, signs in again and lands on `root_url`; it fails if the guard is removed.
Closed 2026-10-25 by /audit independent (target e85b2d4): `Authentication#request_authentication` (`app/controllers/concerns/authentication.rb:58-61`) now sets `session[:return_to_after_authenticating]` only when `request.get? || request.head?`, so a non-GET request that ends an expired session leaves the return-to unset and `after_authentication_url` falls back to `root_url`; the "Your session has ended" alert is unchanged. Sign-out moved to `DELETE /logout` in step 8, and `spec/requests/sessions_spec.rb:169-177` exercises that route: expire a session, `delete logout_path`, sign in again, expect `root_url`. Without the guard the stored URL would be `/logout` and the assertion fails. No new defect found.

## Independent review

**Status:** passed
**Target commit:** e85b2d409ebf614d5d01a17f52f590a7bbca598f
**Base commit:** 1bec3cc62665b93f7c47e9fa00eaae64ff7648bd
**Base ref:** main
**Spec hash:** 93dd23a61b38ac1bfffb366534de831d446479588d2abaf203bce5479bbeaf3a
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-25T03:44:00Z
**Workflow:** regular
**Check required:** no

## Handoff

Review the active spec and the complete `1bec3cc62665b93f7c47e9fa00eaae64ff7648bd..e85b2d409ebf614d5d01a17f52f590a7bbca598f` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-25T03:48:38Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `bundle exec rspec`: pass (241 examples, 0 failures, including system specs)
- `bin/rubocop`: pass (86 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 warnings, 0 errors)
- `bin/bundler-audit`: pass (no vulnerabilities; network approved by the user)
- `bin/importmap audit`: pass (no vulnerable packages; network approved by the user)

## Evidence

- Freshness verified before review: `HEAD` = target, `git merge-base main HEAD` = base, `current-feature.md` SHA-256 matches and the file is tracked, and only `review.md` and `findings.md` differ from the target.
- Reviewed the full `1bec3cc..e85b2d4` delta (51 files) against the spec: Authentication concern, Sessions/Passwords controllers, routes, User/Session/AuditLog/StaffMembership/Current models, migrations and schema, `Staff::CreateFirstAdmin`, rake task, seeds, mailers and views, production/development config, docs edits and every new spec.
- Sessions: signed permanent `httponly`/`same_site: :lax` cookie, `secure` via `force_ssl`; expiry (12 h admin, 14 d others, 30 d absolute) and the deactivated check end the row with an audited `session.revoked`; `last_active_at` throttled to one write a minute.
- Enumeration: sign-in uses `User.active.authenticate_by` (timing-equalised for unknown users) with one generic 422; forgot-password always gives the generic notice; deactivated reset tokens are rejected through `User.active.find_by_password_reset_token!`.
- Password reset: save, `sessions.destroy_all` and `password.reset` audit run in one transaction (`User#reset_password`); token is single use; `params.expect` plus `.to_s` handle malformed input.
- Parameters: sign-in coerces non-scalar values to ""; a hash `email_address` on forgot-password was confirmed to return nil, not raise.
- Routes and return-to: `/login`, `/logout`, `/forgot-password`, `/reset-password/:token` as specified; return-to stored only for GET/HEAD; `request.url` host constrained by production `config.hosts`.
- Audit log: `readonly?` once persisted, actor FK restricts deletes, metadata holds only `session_id`/`reason`/`role` (session id is useless without the signed cookie), no email, password or token.
- First admin: `pg_advisory_xact_lock` is taken inside the transaction before the active-admin check, which serialises concurrent runs under read committed.
- MAIL_FROM: `default from:` lambda reads `ENV["MAIL_FROM"]` with the example.test fallback; production refuses to boot without it unless `SECRET_KEY_BASE_DUMMY` is set.
- CSRF: Rails default forgery protection; all forms use `form_with`/`button_to` with tokens.

## Findings

- F-04 [P3] closed (fix verified against `authentication.rb:58-61` and `sessions_spec.rb:169-177`)
- F-05 [P3] open: password request spec labels still name `/passwords` routes
- F-06 [P3] open: email lookups cannot use the `lower(email_address)` expression index
- F-01 to F-03 remain closed; no P0 or P1 finding is open or fixed

## Remaining risk

- Check was not required and not run; the browser flow is covered only by `spec/system/authentication_spec.rb`.
- `config/deploy.yml` does not yet pass `MAIL_FROM` (or the existing `APP_HOST`) to containers, so production boots will fail until `/release` adds them.
- Reset tokens sit in the URL path, so the Rails "Started GET" log line records them (generator behaviour; tokens expire in 15 minutes and are single use).
- Two concurrent requests on the same expired session could each write a `session.revoked` row (unverified, low impact).
- Rate limiting is per IP only (generator default, as specified); there is no per-account lockout.

## Try it now

1. Run `bin/setup --skip-server` (or `bin/rails db:prepare db:seed`), then `bin/dev`.
2. Open http://localhost:3000, scroll to the footer and click **Sign in**. You land on `/login`.
3. Enter `admin@example.test` with a wrong password. Expect one red alert: "Try another email address or password." Your email stays filled in.
4. Sign in with `admin@example.test` / `development-only-password`. You return to the home page and the footer now shows **Sign out**.
5. Click **Sign out**. You land back on `/login` with "You have signed out."
6. Click **Forgot password?** (`/forgot-password`) and submit `staff@example.test`. Open the newest file in `tmp/mails/` and follow the `/reset-password/.../edit` link. Try a 7-character password to see the inline error, then set an 8+ character one and sign in with it.
7. In `bin/rails console`, run `AuditLog.order(:created_at).pluck(:action)` to see the `session.*` and `password.reset` events.
