# Feature: Account settings and sessions

**From build-plan:** feature 9
**Build attempt:** 1
**Status:** verified
**Branch:** feature/account-settings-and-sessions

## Goal

Every signed-in user can manage their own account at `/account` (P1-18):

- edit their name and time zone
- change their password, which ends their other sessions
- see their active sessions and end any other one

Expired sessions are deleted by a daily `SessionCleanupJob`. Action Cable connections are authenticated from the signed session cookie (P1-19), as the foundation for realtime features in phases 3 and 5.

## In scope

- **Profile** at `/account`: name and time zone, with the email address shown read-only.
- **Password change** on the same page: current password, new password and confirmation. On success it ends every other session for the user, keeps the current one, and records `password.changed`.
- **Sessions** at `/account/sessions`:
  - lists the user's unexpired sessions with device (user agent), IP address, signed-in time and last activity, marking the current one "This device"
  - "End session" on any other session revokes it and records `session.revoked` with reason `ended_by_user`
- **Navigation:** the user's name in the app top bar links to `/account`.
- **Cleanup:** `SessionCleanupJob` deletes expired sessions (the `Session#expired?` rules) in batches. It runs daily through `config/recurring.yml` in production.
- **Action Cable:** `ApplicationCable::Connection` identifies `current_user` from `cookies.signed[:session_id]`. It rejects the connection when:
  - there is no session
  - the session has expired
  - the user is deactivated
  - an administrator's sign-in code is still pending (ADR-010)

  Add `ApplicationCable::Channel` as the empty base.
- **Docs:** add the `password.changed` audit event and the `ended_by_user` reason to `docs/authorization.md` §7.

## Out of scope

- Changing the email address (needs re-verification; not planned in P1).
- Administrators ending another user's sessions (`docs/authorization.md` §6). Deactivation already ends them all (feature 7); a per-user session list for admins can come later.
- Portal navigation entries and client notification preferences (P5-10, feature 34). Clients can open `/account` from the top bar already.
- Any channel or broadcast; this feature only authenticates the connection.

## Build loop

`workflow.stepReview` is `feature` and checkpoint commits are disabled. Build every step in order with its focused specs, then run the full suite, RuboCop and Brakeman once, and present one review packet. This touches passwords, sessions and connection authentication, so the independent review gate (`when-sensitive`) applies before `/complete`.

## Build steps

- [x] **1. Profile page.**
  - Routes: `resource :account, only: %i[ show update ]`, giving `GET /account` and `PATCH /account`.
  - `AccountsController`:
    - Requires authentication; the MFA gate already applies.
    - Uses the admin layout for staff, the portal layout for client users, and the auth layout otherwise.
    - Updates `Current.user` only, with `params.expect(user: %i[ name time_zone ])`.
    - On success, redirects to `/account` with "Your profile is saved."; on failure, 422 with inline errors.
  - The time zone select lists `ActiveSupport::TimeZone.all`, labelled as Rails shows them and valued by IANA name (one option per IANA name), defaulting to the user's value.
  - In the app top bar, the user's name becomes a link to `/account`.
  - **Done when** request specs show:
    - The page renders for an admin, a staff user and a client user, each in their own layout.
    - A name and time zone change saves.
    - A blank name or unknown time zone gives 422.
    - An attempt to change `email_address` is ignored.
    - Signed-out visitors are sent to sign in.

- [x] **2. Password change.**
  - Routes: `namespace :account { resource :password, only: :update }`, giving `PATCH /account/password`. The form lives on `/account`.
  - `User#change_password(current_password:, password:, password_confirmation:, keep:)`. In one transaction it:
    - checks the current password with `authenticate`; a wrong one adds "is incorrect" on `current_password` and returns false
    - saves the new password with the presence check (context `password_reset`, the same one reset uses)
    - destroys every session except `keep`
    - records `password.changed`
  - The controller has `rate_limit to: 10, within: 3.minutes` on update, with the alert "Try again later."
  - On success, redirect to `/account` with "Your password is changed. Other sessions are signed out." On failure, re-render `/account` with 422 and the errors on the password form.
  - **Done when** model and request specs show:
    - A wrong current password is refused and changes nothing.
    - A blank, short or mismatched new password is refused.
    - Success changes the password, keeps the current session and ends the others.
    - The audit row is written, without password values.
    - An eleventh attempt within 3 minutes is refused (with a real counter store, as in `sessions_spec`).

- [x] **3. Session list and revoke.**
  - Routes: `namespace :account { resources :sessions, only: %i[ index destroy ] }`.
  - `Account::SessionsController`:
    - `index` lists `Current.user.sessions`, newest activity first, without expired ones. It loads them in one query and must stay N+1-free.
    - `destroy` finds the session through `Current.user.sessions.find(params[:id])`, so another user's session gives 404. It refuses the current session with "Use Sign out to end this session." and otherwise calls `revoke!(reason: "ended_by_user")`.
  - The view is a stacked list that works at 375 px. User agents and IP addresses are shown as escaped text, the user agent shortened to 80 characters.
  - Add a link to `/account/sessions` from `/account`.
  - **Done when** request specs show:
    - The list shows only the user's own unexpired sessions and marks the current one.
    - Ending another session removes it and that browser is signed out on its next request.
    - Ending the current session is refused.
    - Another user's session id gives 404 and isn't revoked.
    - The list's query count doesn't grow with the number of sessions.

- [x] **4. Session cleanup job.**
  - `SessionCleanupJob#perform` selects candidates in batches of 1,000: sessions inactive for longer than `Session::ADMIN_INACTIVITY_LIMIT`, or created more than `ABSOLUTE_LIMIT` ago. It preloads `user: :staff_membership` and deletes those where `expired?` is true.
  - No audit row is written per deleted session.
  - Add `session_cleanup` to `config/recurring.yml` under production: `class: SessionCleanupJob`, `schedule: every day at 3am`.
  - **Done when** a job spec shows:
    - Expired admin, staff and absolute-age sessions are deleted.
    - Live sessions, including a staff session idle for 13 hours, are kept.
    - The query count stays flat as the number of sessions grows.
    - `config/recurring.yml` parses and names the job.

- [x] **5. Authenticated Action Cable connection and docs.**
  - `app/channels/application_cable/connection.rb`:
    - `identified_by :current_user`
    - `connect` finds the session from `cookies.signed[:session_id]` and calls `reject_unauthorized_connection` in each refused case
    - no activity is recorded on connect
  - Add `app/channels/application_cable/channel.rb`.
  - Update `docs/authorization.md` §7.
  - **Done when** a connection spec (`type: :channel`) shows:
    - A valid staff session connects as that user.
    - A verified admin connects.
    - Each of these is rejected: no cookie, an unknown id, an expired session, a deactivated user, and an admin whose code is pending.
  - The full gate is green: `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`.

## Files / areas

- **Routes:** `config/routes.rb`
- **Controllers:**
  - `app/controllers/accounts_controller.rb`
  - `app/controllers/account/passwords_controller.rb`
  - `app/controllers/account/sessions_controller.rb`
- **Views:**
  - `app/views/accounts/show.html.erb`
  - `app/views/account/sessions/index.html.erb`
  - `app/views/layouts/shared/_app_shell.html.erb` (name links to the account)
- **Model:** `app/models/user.rb` (`change_password`)
- **Job:** `app/jobs/session_cleanup_job.rb`, `config/recurring.yml`
- **Channels:** `app/channels/application_cable/{connection,channel}.rb`
- **Specs:**
  - `spec/requests/account_spec.rb`
  - `spec/requests/account/sessions_spec.rb`
  - `spec/models/user_spec.rb`
  - `spec/jobs/session_cleanup_job_spec.rb`
  - `spec/channels/application_cable/connection_spec.rb`
- **Docs:** `docs/authorization.md` §7

## Data / contracts

- **No migration.** It uses `users.name`, `users.time_zone`, `users.password_digest` and the existing `sessions` columns.
- **Time zone:** stored as an IANA name; the existing inclusion validation applies.
- **Routes:**

| Verb | Path | Action |
|---|---|---|
| GET | `/account` | profile and password forms |
| PATCH | `/account` | save profile |
| PATCH | `/account/password` | change password |
| GET | `/account/sessions` | session list |
| DELETE | `/account/sessions/:id` | end another session |

- **Ownership:** every lookup goes through `Current.user`. A request never names the user, and `email_address` is never permitted.
- **Audit:**
  - `password.changed`: actor and auditable are the user, with `{ sessions_ended: n }`
  - `session.revoked`: `{ session_id:, reason: "ended_by_user" }` (existing `revoke!`)
  - No password value is ever logged or audited; `filter_parameters` already covers `passw`.
- **Cleanup:** sessions are deleted with `delete_all` by id in batches; sessions are leaf rows, so nothing else is cascaded.
- **Cable:** `current_user` is identified only from a session that `Session#expired?`, `User#active?` and `Session#mfa_pending?` all allow.

## Testing

- **Model:** `change_password` success, wrong current password, invalid new password, other sessions ended and current kept, and the audit row.
- **Request:**
  - the profile page for all three actor types, profile save and validation, email ignored
  - password change paths and the rate limit
  - the session list, ending another session, refusing the current one, and 404 for someone else's
  - signed-out redirects
- **N+1:** query-count specs on the session list and the cleanup job.
- **Job:** which sessions are deleted and kept, and the recurring config.
- **Channel:** each connection accept and reject case.

## Notes for the AI

- **Who can use it:** `/account` is for every signed-in user (`docs/authorization.md` §4, "Own profile, password, sessions"). Picking the layout by actor keeps clients inside the portal frame; feature 34 only adds portal navigation.
- **Authorization:** these top-level controllers scope everything through `Current.user` (coding standard) and use no Pundit policy, matching `SessionsController` and `PasswordsController`.
- **Escaping:** user agents are attacker-controlled text. Render them only through escaped ERB, never `html_safe`.
- **Rate limit store:** the test cache is a null store; follow `spec/requests/sessions_spec.rb` for the rate-limit example.
- **Connection specs:** use `rspec-rails`' `type: :channel` connection helpers (`connect`, `cookies.signed`, `have_rejected_connection`). They aren't used in this repo yet, so check the exact API in the installed rspec-rails 8.0.4.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":11457,"specSha256":"5c1cf966edd27997cc1407d29d7a1bbdcb401d255c845f23faeda6553a4b7391","branch":"refs/heads/feature/account-settings-and-sessions","head":"80780d8fce3ed25f70a41bcfe691c38eef6519ec","baseRef":"refs/heads/main","baseCommit":"810b7f7f8b1b205631347a2039fc8067048c5ed8","sourceTree":"23228afba358829fece7b5d18cf28e39f23a2ccd","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** 80780d8fce3ed25f70a41bcfe691c38eef6519ec
**Base commit:** 810b7f7f8b1b205631347a2039fc8067048c5ed8
**Base ref:** main
**Spec hash:** 5c1cf966edd27997cc1407d29d7a1bbdcb401d255c845f23faeda6553a4b7391
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-27T04:34:27Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-27T04:37:19Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `810b7f7f8b1b205631347a2039fc8067048c5ed8..80780d8fce3ed25f70a41bcfe691c38eef6519ec` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`: pass (HEAD, base and spec hash match the request; only `blueprint/context/review.md` differed)
- `bundle exec rspec`: pass (515 examples, 0 failures, 0 pending, includes headless Chrome system specs)
- `bin/rubocop`: pass (159 files inspected, no offenses detected)
- `bin/brakeman --no-pager`: pass (0 security warnings, 0 errors)
- Scratch probe spec outside the repo (`/private/tmp/claude-501/probe/probe_spec.rb`): pass (MFA-pending admin is redirected to the challenge from all four account routes; blank-name 422 renders an empty top-bar link)

## Evidence

- Reviewed the full `810b7f7..80780d8` delta (20 files): controllers, `AccountArea`, `User#change_password`, `SessionCleanupJob`, the cable connection and channel, views, routes, `config/recurring.yml`, docs and all five spec files, plus `Session`, `Authentication`, `Authorization`, `Current`, the layouts, the schema and `filter_parameter_logging.rb`.
- Ownership: every lookup is `Current.user` or `Current.user.sessions.find`; another user's session id gives 404 (spec covered). `email_address` is never permitted (`params.expect(user: %i[ name time_zone ])`, spec covered).
- Password change: `authenticate` before save, save with `password_reset` context plus destroying other sessions plus `password.changed` audit inside one transaction; audit metadata holds only `sessions_ended`; `passw` filter covers all three password params; rate limit 10 per 3 minutes is spec covered with a real counter store.
- CSRF: forms use `form_with` / `button_to` under the default `ActionController::Base` forgery protection (disabled only in test).
- Session list: user agent passes through `truncate` (escapes by default) and IP through `<%= %>`; the escaping spec asserts `&lt;script&gt;`. Expired sessions are filtered; query count is flat (inverse `session.user` plus memoized `staff_membership`).
- Revoke refuses `Current.session`; others use the existing audited `revoke!`; the other browser is signed out on its next request (spec covered).
- `AccountArea` picks admin / portal / auth by `staff?` / `client?`; all three render (admin, staff, client and no-area specs).
- `SessionCleanupJob`: the candidate set (inactive over 12 hours or older than 30 days) is a superset of every `expired?` case; each candidate is rechecked with `expired?(now)` after preloading `user: :staff_membership`; sessions have no dependent rows, so `delete_all` cascades nothing. The spec keeps a 13-hour staff session and has a flat query count. `recurring.yml` is production only, `every day at 3am`, and is parsed by a spec.
- Cable connection: signed cookie only (a tampered unsigned cookie is rejected in a spec); rejects missing, unknown, expired, deactivated and MFA-pending sessions; connect neither records activity nor revokes.
- F-18 and F-19 (feature 8) are not touched by this diff and stay open.

## Findings

- F-20 [P3] open: a failed profile save empties the top-bar account link
- F-21 [P3] open: no regression spec for the MFA gate on /account or for a side-effect-free cable connect
- F-18 [P2] and F-19 [P3] carried forward from feature 8, unchanged

## Remaining risk

- Check was not required and was not run; the browser flows for /account were not exercised by hand (system specs in the suite passed).
- The saved time zone is not yet applied to rendered times; session times show in the app default zone (Pacific/Auckland). This matches the spec's scope.
- Cleanup scans every session idle over 12 hours daily without a `last_active_at`-only or `created_at` index; fine at current scale, unprofiled.
- The password-change rate limit is keyed by IP (the Rails default), not by user; acceptable because the endpoint already requires a signed-in session.

## Try it now

1. Run `bin/rails db:seed` (it only adds missing records), then `bin/dev`, and open http://localhost:3000/login. Sign in as `staff@example.test` / `development-only-password`.
2. Click your name in the top bar (shown from tablet width up). You land on **/account** with your profile and a password form. The email address is shown but can't be edited.
3. Change your name, pick another time zone and click **Save profile**. You see "Your profile is saved." and the top bar shows the new name.
4. Open a private window and sign in as the same user there. Back in the first window, click **See where you're signed in**. You see two sessions, one marked "This device".
5. Click **End session** on the other one and confirm. You see "That session is ended." Reload the private window: it is sent to the sign-in page.
6. On **/account**, enter a wrong current password and a new password, then click **Change password**. You see "is incorrect" on the current password field and nothing changes.
7. Sign out and sign in as `client@example.test`. Click your name: the same account page opens inside the client portal frame.
