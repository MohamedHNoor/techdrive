# Feature: Administrator email MFA

**From build-plan:** feature 8
**Build attempt:** 1
**Status:** verified
**Branch:** feature/administrator-email-mfa

## Goal

Every new administrator session must be confirmed with a 6-digit code emailed to the administrator before it can open anything behind sign-in (ADR-010, P1-16). The code expires after 10 minutes and allows 5 attempts. A new code replaces the old one, and resends are rate limited to 1 per minute and 5 per hour. Staff and client sessions are unaffected.

## In scope

- **Code sending (`Mfa::SendCode`):**
  - Generates the code with `SecureRandom`.
  - Stores only its HMAC digest on the pending `sessions` row, with `mfa_code_sent_at`, and resets `mfa_code_attempts` to 0.
  - Emails it with `MfaMailer.code` using `deliver_now`, so sign-in never waits on the job queue.
  - Records `mfa.code_sent`.
- **Code checking (`Mfa::VerifyCode`):**
  - Compares digests with `ActiveSupport::SecurityUtils.secure_compare`.
  - On success it sets `mfa_verified_at`, clears the digest, and records `mfa.verified`.
  - On failure it counts the attempt and records `mfa.failed` with a reason.
- **Sign-in:** after a correct password, an administrator's new session is created unverified, a code is sent, and they are redirected to `/mfa/challenge`.
- **Gate:** while an administrator's session is unverified, every authenticated request except the challenge, resend and sign-out redirects to `/mfa/challenge`. Public pages stay public.
- **Challenge page `/mfa/challenge`** (auth layout):
  - a code field with sign-out and resend options
  - a clear message for each error state: wrong (with attempts left), expired, locked, resend too soon
  - after verification, the admin goes to the stored return-to path or their area
- **Resend (`POST /mfa/code`):**
  - A new code replaces the old one and resets attempts.
  - Limited to 1 per minute per session (from `mfa_code_sent_at`) and 5 per hour per session (Rails `rate_limit`).
- **Docs:** note the gate placement in `docs/architecture.md` §2 and add the challenge routes.

## Out of scope

- MFA for staff or client users; ADR-010 requires it for administrators only.
- Recovery codes, TOTP and passkeys (ADR-010).
- The session list and revoke, and the session cleanup job (feature 9).
- Production mail delivery setup with Resend (OD-03, `/release`). Development keeps file delivery, and test uses test delivery.

## Build loop

`workflow.stepReview` is `feature` and checkpoint commits are disabled. Build every step in order with its focused specs, then run the full suite, RuboCop and Brakeman once, and present one review packet. This is authentication work, so the independent review gate (`when-sensitive`) applies before `/complete`.

## Build steps

- [x] **1. Session MFA state, code services and mailer.**
  - `Session`:
    - `MFA_CODE_LIFETIME = 10.minutes`, `MFA_MAX_ATTEMPTS = 5`
    - `mfa_required?`, true when `user.admin?`
    - `mfa_pending?`, true when required and `mfa_verified_at` is nil
  - `Mfa::SendCode.call(session)`:
    - generates a zero-padded 6-digit code: `format("%06d", SecureRandom.random_number(1_000_000))`
    - in one transaction, writes `mfa_code_digest`, `mfa_code_sent_at` and `mfa_code_attempts: 0`, and records `mfa.code_sent` (metadata: session id)
    - after commit, sends `MfaMailer.code(session.user, code).deliver_now`
  - Digest: `OpenSSL::HMAC.hexdigest("SHA256", key, "#{session.id}:#{code}")`, where the key comes from `Rails.application.key_generator.generate_key("mfa code", 32)`. Binding the session id means a code is only valid for the session it was sent for.
  - `Mfa::VerifyCode.call(session, code)` returns `:verified`, `:wrong`, `:expired` or `:locked`:
    - It locks the session row (`session.lock!`) so concurrent guesses can't share one attempt.
    - `:expired` when there is no digest or the code is older than 10 minutes.
    - `:locked` when attempts are already at 5.
    - Otherwise it increments the attempts, then compares digests with `secure_compare`. Input is stripped of spaces; anything that isn't 6 digits counts as wrong.
    - On success it sets `mfa_verified_at` and clears the digest.
    - It records `mfa.verified`, or `mfa.failed` with `{ reason:, attempts: }`.
  - `MfaMailer.code(user, code)`:
    - HTML and text versions, subject "Your Nodeva Digital sign-in code"
    - shows the code, says it expires in 10 minutes, and says to ignore the email and change the password if you didn't just sign in
    - add a preview
  - **Done when** the model, service and mailer specs pass. They must cover:
    - The code is 6 digits and only its digest is stored.
    - A code sent for one session fails on another.
    - Verification succeeds, and the digest is then cleared.
    - A wrong code counts an attempt.
    - The code expires after 10 minutes (`travel`).
    - After 5 wrong attempts even the right code is `:locked`.
    - Sending again makes the old code fail and resets attempts.
    - Each path writes the right audit row, and no code or digest appears in audit metadata.
    - The mail contains the code in both parts.

- [x] **2. Challenge, resend and sign-in flow.**
  - Routes: `namespace :mfa { resource :challenge, only: %i[ show update ]; resource :code, only: :create }`. These give `GET` and `PATCH /mfa/challenge`, and `POST /mfa/code` for resend.
  - Sign-in: `SessionsController#create` calls `Mfa::SendCode` when `session.mfa_required?` and redirects to `mfa_challenge_path`. The stored return-to path is kept. Other users are unchanged.
  - `Mfa::ChallengesController` (auth layout):
    - `show` redirects to `after_authentication_url` when nothing is pending.
    - `update` maps the `VerifyCode` result:
      - verified: redirect to `after_authentication_url`
      - wrong: 422 with "That code is incorrect. N attempts left."
      - expired: 422 with "That code has expired. Send a new code."
      - locked: 422 with "Too many incorrect codes. Send a new code."
  - `Mfa::CodesController#create`:
    - Refuses within 1 minute of `mfa_code_sent_at` with "Wait a minute before asking for another code."
    - Has `rate_limit to: 5, within: 1.hour, by: -> { Current.session.id }`, with the alert "Too many codes requested. Try again later."
    - Otherwise sends a code and redirects to the challenge with "We've sent a new code."
  - The challenge view:
    - a one-time-code field: `autocomplete="one-time-code"`, `inputmode="numeric"`, `maxlength="6"`, labelled "Verification code"
    - the hint "We emailed a 6-digit code to <email>. It expires in 10 minutes." with the email escaped
    - the error rendered inline and announced (`role="alert"`)
    - a "Send a new code" button and a Sign out button
  - **Done when** `spec/requests/mfa_spec.rb` covers each path:
    - An admin sign-in emails a code and redirects to the challenge.
    - The right code lands in `/admin`, or on a stored return-to path.
    - Wrong, expired and locked codes each give 422 with their message.
    - A resend within a minute is refused.
    - A sixth resend in an hour is refused (with a real counter store, as in `sessions_spec`).
    - Staff and client sign-in send no code.

- [x] **3. The gate, spec helpers and docs.**
  - In the `Authentication` concern, add `before_action :require_mfa_verification`. It runs after `require_authentication`, only when a session was resumed, and redirects to `mfa_challenge_path` while `Current.session.mfa_pending?`.
  - `Mfa::ChallengesController`, `Mfa::CodesController` and `SessionsController#destroy` skip it. Controllers with `allow_unauthenticated_access` don't resume a session in a before action, so public pages are unaffected.
  - Update the spec helpers so `sign_in_as` and `sign_in_through_browser` complete the challenge for administrators: they read the code from the last delivered `MfaMailer.code` email. `mfa: false` stops at the challenge.
  - Add a sessions factory trait `:mfa_verified`.
  - Docs:
    - `docs/architecture.md` §2: the gate lives in the `Authentication` concern, so every authenticated area, including feature 9's account pages, is covered.
    - `docs/authorization.md` §6: the `/mfa` routes.
  - **Done when** these specs pass:
    - An unverified admin session gets a redirect to the challenge on `/admin`, `/admin/staff`, `/admin/styleguide` and `/portal`.
    - Sign-out still works while unverified.
    - Public pages still render.
    - A verified admin session works everywhere it did before.
    - The route walk, every existing admin request and system spec, and one new system spec (admin signs in, reads the emailed code, enters it, lands on `/admin`) pass.
    - The full gate is green: `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`.

- [x] **4. Repair F-17: keep submitted codes out of the logs.**
  - Add an exact-match `/\Acode\z/` entry to `filter_parameters`. The "Parameters:" log line then shows `"code" => "[FILTERED]"` for `PATCH /mfa/challenge`. Names that merely contain "code" are still logged.
  - **Done when** a request spec shows `request.filtered_parameters["code"]` is `[FILTERED]` after a challenge submission, the spec fails without the filter, and the full gate stays green.

## Files / areas

- **Models:** `app/models/session.rb`
- **Services** (the digest is `Session#mfa_digest_for`):
  - `app/services/mfa/send_code.rb`
  - `app/services/mfa/verify_code.rb`
- **Mailer:**
  - `app/mailers/mfa_mailer.rb`
  - `app/views/mfa_mailer/code.{html,text}.erb`
  - `spec/mailers/previews/mfa_mailer_preview.rb`
- **Controllers:**
  - `app/controllers/mfa/challenges_controller.rb`
  - `app/controllers/mfa/codes_controller.rb`
  - `app/controllers/sessions_controller.rb`
  - `app/controllers/concerns/authentication.rb`
- **Views:** `app/views/mfa/challenges/show.html.erb`
- **Routes:** `config/routes.rb`
- **Specs:**
  - `spec/models/session_spec.rb`
  - `spec/services/mfa/*_spec.rb`
  - `spec/mailers/mfa_mailer_spec.rb`
  - `spec/requests/mfa_spec.rb`
  - `spec/system/mfa_spec.rb`
  - `spec/support/authentication_helpers.rb`
  - `spec/factories/sessions.rb`
- **Docs:**
  - `docs/architecture.md` §2
  - `docs/authorization.md` §6

## Data / contracts

- **No migration.** `sessions.mfa_code_digest`, `mfa_code_sent_at`, `mfa_code_attempts` (default 0) and `mfa_verified_at` already exist.
- **Code:** 6 decimal digits from `SecureRandom`. It is never stored, logged, or put in audit metadata or flash.
- **Digest:** lowercase hex HMAC-SHA256 over `"<session id>:<code>"`, keyed from `secret_key_base` through `key_generator` with the purpose `"mfa code"`. It is cleared on success.
- **Lifetime and limits:**
  - valid for 10 minutes from `mfa_code_sent_at`
  - 5 attempts per code
  - a new code invalidates the old one and resets attempts
  - resend at most 1 per minute and 5 per hour per session
- **Verification:** `mfa_verified_at` set means the session is verified for its lifetime. Admin sessions already expire after 12 hours of inactivity.
- **Routes:**

| Verb | Path | Action |
|---|---|---|
| GET | `/mfa/challenge` | code form |
| PATCH | `/mfa/challenge` | verify |
| POST | `/mfa/code` | send a new code |

- **Audit:**
  - `mfa.code_sent`: `{ session_id: }`
  - `mfa.verified`: `{ session_id: }`
  - `mfa.failed`: `{ session_id:, reason: "wrong" | "expired" | "locked", attempts: }`
  - The actor is the administrator in each case.

## Testing

- **Model and service:** generation, digest-only storage, session binding, success, wrong, expiry with `travel`, lockout after 5, replacement on resend, and the audit rows.
- **Mailer:** both parts contain the code and the expiry.
- **Request:** sign-in redirect, each challenge result, resend limits (1 per minute; 5 per hour with a real counter store), staff and client unaffected, the gate on admin and portal routes, sign-out while unverified, and return-to after verification.
- **System:** one admin sign-in through the emailed code in headless Chrome. Existing admin system specs pass through the updated helper.

## Notes for the AI

- **Gate placement:** P1-16 names `Admin::BaseController`, but ADR-010 says an unverified session can reach only the challenge and sign-out. The gate goes in the `Authentication` concern so feature 9's account pages are covered without remembering to add it. `docs/architecture.md` is updated to match.
- **Mail failures:** `deliver_now` errors are not rescued. A delivery failure is an unexpected error: it reaches the error page, and the admin signs in again. Production delivery is configured in `/release`.
- **Lockout recovery:** with one administrator, an admin who loses access to their mailbox is restored from the console (ADR-010).
- **Rendering:** the code field and messages use the existing form builder and alert components, with escaped ERB only.
- **Rate limit store:** the test cache is a null store, so follow `spec/requests/sessions_spec.rb` to test the hourly limit with a real counter.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":12963,"specSha256":"baefc7caf4002abbc53c268403bf108030433cb096ef843de1e72857d1797174","branch":"refs/heads/feature/administrator-email-mfa","head":"16af5bf4d34f84a4ed5f68418457e244bda13b2d","baseRef":"refs/heads/main","baseCommit":"13045751ac11fec2c40887a13e71401c927c6df5","sourceTree":"aafa60a2f82d8fa6bc12adf9113e0543051d6b1e","landing":"local-merge","absentOptional":[]} -->

## Findings

### 8/F-16 [P3] closed - No spec pins the request logger to the configured log tags

**File:** config/initializers/token_path_log_filter.rb:12, spec/config/token_path_log_filter_spec.rb:9
**Found:** 2026-10-26 by /audit independent (scope: current; lens: tests)
**Why it matters:** The swap passes `Rails.application.config.log_tags` as the logger's taggers, and today
that is right: in production the middleware gets `[[:request_id]]`, the same arguments as Rails' default
`middleware.use ::Rails::Rack::Logger, config.log_tags`. A production-env runner confirmed this, and a tagged
logger printed `[rid-1] Started GET "/invitations/[FILTERED]..."`. But the spec builds the logger with `[]` and
only checks the class in the stack. If the third argument were dropped or changed, every spec would still
pass, and production logs would silently lose their `request_id` tags. The test env sets no log tags, so
nothing else would notice.
**Suggested fix:** In the middleware example, add
`expect(Rails.application.middleware.find { it.klass == described_class }.args).to eq([ Rails.application.config.log_tags ])`.
No current requirement is lost.
**Resolution:** Fixed by fix/pin-the-request-logger-s-log-tags: `spec/config/token_path_log_filter_spec.rb` now expects the `TokenPathFilteringLogger` middleware args to equal `[ Rails.application.config.log_tags ]`. Removing the argument from the swap makes it fail (expected `[nil]`, got `[]` in test). Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current, fresh subagent): re-read `config/initializers/token_path_log_filter.rb:12` and `spec/config/token_path_log_filter_spec.rb:14-18`. The example compares the live middleware's `args` with `[ Rails.application.config.log_tags ]`, so dropping or changing the third swap argument fails it. The repair adds no new defect, and the spec passes in the full suite (479 examples, 0 failures).

### 8/F-17 [P1] closed - Submitted MFA codes are written to the request log in plain text

**File:** config/initializers/filter_parameter_logging.rb:6, app/controllers/mfa/challenges_controller.rb:16
**Found:** 2026-10-26 by /audit independent (scope: current; lens: security)
**Why it matters:** The spec's data contract says the code "is never stored, logged, or put in audit metadata or flash". `PATCH /mfa/challenge` sends it as the `code` parameter, and `filter_parameters` (`:passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc`) matches nothing in `code`. Action Controller writes the `Parameters:` line at info level, which is production's default `log_level`, so every submitted code reaches the log. After the full suite, `log/test.log` holds 216 lines like `Parameters: {"code" => "NNNNNN", ...}` with real 6-digit values. The practical risk is low, because a submitted correct code is used up by that same request. But the contract for this authentication value is broken, and nothing checks it.
**Suggested fix:** Add an exact-match filter such as `/\Acode\z/` to `Rails.application.config.filter_parameters`. A bare `:code` would also hide unrelated keys like `postcode`. Add a spec that checks `ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter("code" => "123456")` returns `[FILTERED]`. No current requirement is lost.
**Resolution:** Fixed in feature 8 step 4: `config/initializers/filter_parameter_logging.rb` adds an exact-match `/\Acode\z/` filter, so the Parameters line shows `"code" => "[FILTERED]"`. `spec/requests/mfa_spec.rb` checks `request.filtered_parameters["code"]` after a challenge submission and fails without the filter. Awaiting re-review.
Closed 2026-10-26 by /audit independent (scope: current, fresh subagent): re-read `config/initializers/filter_parameter_logging.rb:7-10` and `spec/requests/mfa_spec.rb:42-46`. A test-env runner showed the configured filters give `{"code" => "[FILTERED]", "postcode" => "6011"}`, and the same list without `/\Acode\z/` gives `{"code" => "123456"}`. So the spec depends on this entry, and the exact match leaves unrelated names logged. After a full-suite run, `log/test.log` has 71 `Parameters: {"code" => "[FILTERED]"}` lines and no plain 6-digit `code` parameter. The repair adds no new defect. A separate path that logs the emailed code (the mailer debug dump) is tracked as F-18.

## Independent review

**Status:** passed
**Target commit:** 16af5bf4d34f84a4ed5f68418457e244bda13b2d
**Base commit:** 13045751ac11fec2c40887a13e71401c927c6df5
**Base ref:** main
**Spec hash:** baefc7caf4002abbc53c268403bf108030433cb096ef843de1e72857d1797174
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-26T02:01:00Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-26T02:07:29Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `13045751ac11fec2c40887a13e71401c927c6df5..16af5bf4d34f84a4ed5f68418457e244bda13b2d` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `bundle exec rspec`: pass (480 examples, 0 failures, includes headless Chrome system specs)
- `bin/rubocop`: pass (148 files inspected, no offenses detected)
- `bin/brakeman --no-pager`: pass (0 security warnings, 0 errors)
- `RAILS_ENV=test bin/rails runner` (filter check without the `/\Acode\z/` entry): pass, the entry is what filters `code`, and `postcode` stays visible

## Evidence

- Freshness: `HEAD` = target, `git merge-base main HEAD` = base, `shasum -a 256 blueprint/context/current-feature.md` = spec hash (spec is tracked), and only `blueprint/context/findings.md` and `blueprint/context/review.md` differ from the target.
- Reviewed all 25 files in `13045751..16af5bf`: the Session model, the `Mfa::SendCode` and `Mfa::VerifyCode` services, the mailer and its views, both MFA controllers, `SessionsController`, the `Authentication` concern, the challenge view, routes, the filter initializer, docs, and all specs and helpers. Also read the unchanged callers: the admin, client and public base controllers, passwords, invitations, dev previews, `Current`, the form builder, field and alert components, and the layouts.
- Code and digest: the code comes from `SecureRandom` and is zero-padded to 6 digits. Only the HMAC-SHA256 of `"<session id>:<code>"` is stored, keyed through `key_generator("mfa code")`. Digests are compared with `secure_compare` after a 6-digit format check. The digest is cleared on success.
- Expiry, lockout and concurrency: expiry is checked before the attempt count. Attempts at 5 or more return `:locked` without incrementing. `with_lock` emits `SELECT ... FOR UPDATE` (seen in the log and pinned by a spec), and the attempt is counted before the compare.
- Resend: a new code resets attempts and replaces the digest. A resend within 1 minute of `mfa_code_sent_at` is refused. `rate_limit` allows 5 an hour, keyed by the session id, and runs after `require_authentication` and `require_pending_challenge`, so `Current.session` is always set. Production uses `solid_cache_store`.
- Gate: `require_mfa_verification` runs after `require_authentication` on every `ApplicationController` descendant. Only the challenge, the code resend and `sessions#destroy` skip it. Unauthenticated-access controllers don't resume a session before the gate, so public pages, login, password reset and invitations are unaffected. No route reaches a controller outside `ApplicationController` except `rails/health`. No redirect loop is possible: an unverified admin on `/login` goes to `/admin`, then the challenge, and a verified or non-admin session on `/mfa/*` goes to its area. Return-to is kept through sign-in and the challenge, and is checked as internal.
- Redaction: after the full suite, `log/test.log` has 71 `Parameters: {"code" => "[FILTERED]"}` lines and no plain `code` parameter. Audit metadata holds only `session_id`, `reason` and `attempts`. Flash never carries the code. The challenge field renders `value: nil`. The mail body dump at debug level still contains the code (F-18).
- Escaping and accessibility: the hint email and the alert message go through `<%= %>` in `_field` and `_alert` and are escaped. The field has a visible label, `autocomplete="one-time-code"`, `inputmode="numeric"`, `maxlength="6"`, and a hint linked with `aria-describedby`. The error alert has `role="alert"`.
- Performance: the session lookup preloads `user: :staff_membership`, so `mfa_pending?` adds no query on each request. A verify costs 9 queries, constant, because `with_lock` reloads the session. No N+1 found.
- Tests: the specs would fail if the guarded code were removed. That covers the gate redirects, the sign-out skip, the lockout, the row lock (`FOR UPDATE`), the session binding, replacement on resend, the hourly limit with a real counter, the filtered `code` parameter, and return-to. The full-suite run found no skipped or focused specs.

## Findings

- F-17 [P1] closed: the submitted `code` parameter is now filtered by an exact match, verified by the runner check and the log
- F-18 [P2] open: Action Mailer's debug-level delivery dump writes the emailed code to the log (dev and test now, production only at debug level)
- F-19 [P3] open: the challenge says a code was emailed for pending sessions that never got one (sessions open at deploy, or a staff user promoted to admin)

## Remaining risk

- Brute-force ceiling: the limits are per session (5 guesses per code, 5 resends an hour), and sign-in is limited only to 10 per 3 minutes per IP. Someone who has the password can open many sessions, and each one brings fresh guesses. Each attempt emails the administrator, and the parameters match ADR-010, but nothing locks the account across sessions.
- The 1-per-minute resend check reads `mfa_code_sent_at` without a lock, so two simultaneous resends can both send. The hourly `rate_limit` still bounds this, and the later code wins.
- Production mail delivery (OD-03) is not configured yet. `deliver_now` failures are not rescued by design and were not exercised.
- Check (`/check`) was not required and was not run. The browser flow is covered only by `spec/system/mfa_spec.rb` and the existing system specs through the updated helper.
- No unavailable verification commands.

## Try it now

1. Run `bin/dev` and open http://localhost:3000/login. Sign in as `admin@example.test` / `development-only-password`. You land on **Enter your sign-in code**, which shows "We emailed a 6-digit code to admin@example.test. It expires in 10 minutes."
2. Visit http://localhost:3000/admin directly. You're sent back to the code page.
3. Enter `000000` and click **Verify**. You see "That code is incorrect. 4 attempts left."
4. Click **Send a new code** straight away. You see "Wait a minute before asking for another code."
5. Open the newest "Your Nodeva Digital sign-in code" file in `tmp/mails/`. Enter its code and click **Verify**. You land on `/admin` with "Welcome, Avery Admin". In the `bin/dev` log the challenge request shows `"code" => "[FILTERED]"`.
6. Sign out and sign in as `staff@example.test`. No code is asked for, and you go straight to `/admin`.
