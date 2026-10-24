# Feature: UUID keys and base configuration

**From build-plan:** feature 2
**Build attempt:** 1
**Branch:** feature/uuid-keys-and-base-configuration
**Status:** verified

## Goal

Set the app-wide defaults that every later table and page relies on, before the
first migration exists:

- UUID primary keys
- the New Zealand time zone and date formats
- production SSL and host protection, driven by `APP_HOST`
- an enforced Content Security Policy with script nonces
- Active Record Encryption keys in credentials

Tasks P1-03 and P1-04 in `docs/project-plan.md`; ADR-003, A-11.

## In scope

- **UUID keys (P1-03).**
  - `config/initializers/generators.rb` with
    `g.orm :active_record, primary_key_type: :uuid`, exactly as in
    `docs/database-schema.md` §1.
  - `ApplicationRecord` sets `self.implicit_order_column = :created_at`.
  - UUIDs come from PostgreSQL's built-in `gen_random_uuid()`, so no
    `pgcrypto` extension is needed (PG 13+; local PG 14).
- **Time zone and locale (P1-04).**
  - `config.time_zone = "Pacific/Auckland"`. Active Record still stores UTC
    (Rails default `default_timezone :utc`, unchanged).
  - In `config/application.rb`:
    - `config.i18n.available_locales = [ :en, :"en-NZ" ]`
    - `default_locale = :"en-NZ"`
    - `fallbacks = [ :en ]`
  - Remove `config.i18n.fallbacks = true` from production. It would fall back
    to `en-NZ` itself and lose Rails' built-in `en` strings.
  - Add `config/locales/en-NZ.yml` with NZ day-first date and time formats (see
    Data / contracts).
  - Don't override number formats: Rails' `en` defaults (`,` thousands, `.`
    decimal) are already correct for NZ. Currency display stays with the
    planned `money` helper (P3, design-system §7.2).
- **Content Security Policy (P1-04).** Enforce it in every environment
  (`config/initializers/content_security_policy.rb`). Policy under Data /
  contracts.
- **Production SSL, hosts and mailer URLs (P1-04)**, in
  `config/environments/production.rb`:
  - `config.assume_ssl` and `config.force_ssl` on.
  - `/up` excluded from the HTTPS redirect and from host checks, so the plain
    HTTP health check keeps working.
  - `config.hosts` limited to `APP_HOST`.
  - `action_mailer.default_url_options` set to
    `{ host: APP_HOST, protocol: "https" }`.
  - Production refuses to boot when `APP_HOST` is blank, with a clear message.
    The check is skipped when `SECRET_KEY_BASE_DUMMY` is set, so the
    Dockerfile's `assets:precompile` build step still works.
- **Encryption keys (P1-04).** Run `bin/rails db:encryption:init` and add the
  three keys to `config/credentials.yml.enc` under `active_record_encryption`.
  No model uses `encrypts` yet.
- **Specs** for the UUID, time zone, locale and CSP settings.
- **Docs:**
  - Tick P1-03 and P1-04.
  - Correct the `ENV.fetch("APP_HOST")` snippet in `docs/deployment.md` §4 to
    match what is built.
  - Add the two CSP decisions below to `docs/decisions.md`.

## Out of scope

- **Models, tables and migrations.** None in this feature. Users come in
  feature 5, along with applying each user's time zone (`Time.use_zone`).
  `site_settings.time_zone` comes in feature 10.
- **Layouts and `<html lang>`.** These come in feature 3, which must use
  `content_security_policy_nonce` for its pre-paint theme script.
- **The `money` helper and currency formats** (P3).
- **Test-environment encryption keys.** They come with the first model that
  calls `encrypts`; nothing reads them before then.
- **Other boot checks from deployment §4** (Stripe key mode, other env vars).
  Each comes with its integration: Resend in P2, Stripe in P6.
- **`APP_HOST` in `config/deploy.yml`.** Waits for the hosting and domain
  decisions (OD-01, OD-02, P8-05).
- **Session cookie settings** (feature 5).

## Build loop

`workflow.stepReview` is `feature`, so implement every step, then present one
review packet. `checkpointCommits` is `disabled`, so make no step commits.
`/complete` makes the single feature commit.

## Build steps

- [x] 1. **UUID keys.**
  - Add the generators initializer and set `implicit_order_column` on
    `ApplicationRecord`.
  - Add `spec/config/uuid_primary_keys_spec.rb`, which asserts:
    - the generator option `primary_key_type` is `:uuid`
    - `ApplicationRecord.implicit_order_column` is `"created_at"`
  - Done when:
    - the spec passes
    - `bin/rails generate model ProbeRecord name:string` writes a migration
      containing `create_table :probe_records, id: :uuid`
    - after `bin/rails destroy model ProbeRecord`, `git status` shows no
      leftover files
- [x] 2. **Time zone and locale.**
  - Apply the time zone and i18n settings and add `config/locales/en-NZ.yml`.
  - Add `spec/config/locale_and_time_zone_spec.rb`, which asserts:
    - `Time.zone.tzinfo.identifier == "Pacific/Auckland"`
    - `ActiveRecord.default_timezone == :utc`
    - `I18n.default_locale == :"en-NZ"`
    - `I18n.l(Date.new(2026, 10, 5))` gives `"05/10/2026"`
    - `I18n.l(Date.new(2026, 10, 5), format: :long)` gives `"5 October 2026"`
    - `I18n.t("errors.messages.blank")` gives `"can't be blank"`, which shows
      the fallback to `en` works
  - Done when that spec passes and `bin/rails runner 'puts Time.zone.name'`
    runs in development.
- [x] 3. **Content Security Policy.**
  - Write the initializer.
  - Extend `spec/requests/smoke_spec.rb`: the `Content-Security-Policy` header
    on `GET /` contains:
    - `script-src 'self' 'nonce-`
    - `object-src 'none'`
    - `frame-ancestors 'none'`
    - `base-uri 'self'`
  - Extend `spec/system/smoke_spec.rb`: `window.Turbo` is defined. This proves
    the importmap scripts ran with the nonce under the enforced policy.
  - Done when the full suite passes.
- [x] 4. **Production SSL, hosts and boot check.** Apply the production
  settings. Done when these three runner checks behave as stated (output
  recorded):
  - With `APP_HOST`, it prints `true`, the host list and
    `{host: "nodeva.example.test", protocol: "https"}`:
    `RAILS_ENV=production APP_HOST=nodeva.example.test bin/rails runner 'p Rails.application.config.force_ssl, Rails.application.config.hosts, ActionMailer::Base.default_url_options'`
  - The same command without `APP_HOST` exits non-zero with the APP_HOST
    message.
  - `RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails runner 'puts :ok'`
    prints `ok`. This mirrors the Docker asset build.
- [x] 5. **Encryption keys.**
  - Generate the keys and write them into credentials non-interactively, using
    the local `config/master.key`.
  - Never print the key values in the transcript or logs.
  - Done when:
    - `bin/rails runner 'p ActiveRecord::Encryption.config.primary_key.present?'`
      prints `true` in development
    - `git status` shows `config/credentials.yml.enc` modified
    - `config/master.key` is still ignored (`git check-ignore`)
- [x] 6. **Docs.**
  - Tick P1-03 and P1-04 in `docs/project-plan.md`.
  - Fix the `docs/deployment.md` §4 bullets: the APP_HOST boot check, the `/up`
    exclusions and `SECRET_KEY_BASE_DUMMY`.
  - Record the CSP decisions in `docs/decisions.md`.
  - Done when the edited docs match the built config and one final `bin/ci`
    run passes every step.

## Files / areas

- `config/initializers/generators.rb` (new)
- `app/models/application_record.rb`
- `config/application.rb`, `config/environments/production.rb`
- `config/locales/en-NZ.yml` (new)
- `config/initializers/content_security_policy.rb`
- `config/credentials.yml.enc`
- `spec/config/uuid_primary_keys_spec.rb`,
  `spec/config/locale_and_time_zone_spec.rb` (new)
- `spec/requests/smoke_spec.rb`, `spec/system/smoke_spec.rb`
- `docs/project-plan.md`, `docs/deployment.md`, `docs/decisions.md`

## Data / contracts

No migrations. The configuration contracts:

### `en-NZ.yml`

These display formats are a reversible choice; the plans don't fix them.

```yaml
en-NZ:
  date:
    formats:
      default: "%d/%m/%Y"      # 05/10/2026
      short: "%-d %b"          # 5 Oct
      long: "%-d %B %Y"        # 5 October 2026
  time:
    formats:
      default: "%d/%m/%Y %-I:%M %p"   # 05/10/2026 3:30 PM
      short: "%-d %b, %-I:%M %p"      # 5 Oct, 3:30 PM
      long: "%-d %B %Y, %-I:%M %p"    # 5 October 2026, 3:30 PM
```

Day and month names and `date.order` fall back to `en`.

### CSP

| Directive | Value |
|---|---|
| `default-src` | `'self'` |
| `script-src` | `'self'` plus a per-request nonce |
| `style-src` | `'self' 'unsafe-inline'` |
| `img-src` | `'self' data:` |
| `font-src` | `'self' data:` |
| `connect-src` | `'self'` (same-origin Action Cable) |
| `object-src` | `'none'` |
| `base-uri` | `'self'` |
| `frame-ancestors` | `'none'` |

- **Nonce:** generated by `->(_request) { SecureRandom.base64(16) }`, with
  `content_security_policy_nonce_directives = %w[ script-src ]`.
  `javascript_importmap_tags` and `csp_meta_tag` pick it up.
- **Decision 1, no style nonce.** `style="…"` attributes cannot carry a nonce,
  so `style-src` uses `'unsafe-inline'` instead. That keeps the prototypes'
  inline widths and the Turbo progress bar working, while script injection
  stays blocked.
- **Decision 2, no `form-action` yet.** Chrome applies `form-action` to the
  redirect after a form post, so the P6 Stripe Pay Now redirect would be
  blocked unless Checkout's origin is listed. P6 adds the directive with that
  origin.
- **Not report-only:** the policy is enforced in every environment.

### Production host settings

- `app_host = ENV["APP_HOST"].presence`.
- If it is nil and `ENV["SECRET_KEY_BASE_DUMMY"]` is blank, raise
  `"APP_HOST must be set in production (the public host name, e.g. nodeva.example)"`.
- `config.hosts = [ app_host ].compact`.
- `config.host_authorization = { exclude: ->(request) { request.path == "/up" } }`.
- `config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }`.

### Credentials

An `active_record_encryption:` block with `primary_key`, `deterministic_key`
and `key_derivation_salt`, in exactly the shape `db:encryption:init` outputs.

## Testing

| Purpose | Command |
|---|---|
| Focused | `bundle exec rspec spec/config spec/requests` |
| Browser | `bundle exec rspec spec/system` |
| Final | `bin/ci` |

- The production checks in step 4 are `bin/rails runner` evidence, not specs.
  Their output goes in the review packet.
- Not proven here: real HTTPS and host-header behaviour behind the proxy.
  Those are checked at P8.

## Notes for the AI

- Use Context7 for the current Rails 8.1 CSP nonce API and the
  `host_authorization` and `ssl_options` exclude syntax before editing.
- Edit credentials without an interactive editor: for example, set `EDITOR` to
  a small script that appends the generated block. Confirm with
  `bin/rails credentials:show | grep -c active_record_encryption`. Never echo
  the keys.
- In `production.rb`, keep the generator comments and replace only the
  commented lines that change.
- The `ProbeRecord` generator check is evidence only and must leave no files.
- No AI attribution in commits.

## Implementation notes

- The CSP decisions are recorded as ADR-028 in `docs/decisions.md`.
- A negative check showed the system spec catches a broken nonce. With
  `content_security_policy_nonce_directives` set to `[]`, the spec fails with
  `window.Turbo` `"undefined"`. The setting was restored afterwards.
- The `ProbeRecord` generator check wrote `create_table :probe_records,
  id: :uuid`. It was destroyed, and the empty `db/migrate` and `spec/models`
  directories were removed.
- `secret_key_base` still decrypts after the credentials edit.



<!-- blueprint:completion {"schemaVersion":2,"specBytes":11585,"specSha256":"bac9feefa50e9e07ac80b644186ee09846029e0f06645c821e01903226ebd4ed","branch":"refs/heads/feature/uuid-keys-and-base-configuration","head":"f3f5038571245c954ad4eba1dbca64be1d5f5894","baseRef":"refs/heads/main","baseCommit":"8e30d4aa36061f0e3961439c3fa4665bb72d1ed0","sourceTree":"9f390e8156c480ca1b38219a036ea42f9f8538de","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** f3f5038571245c954ad4eba1dbca64be1d5f5894
**Base commit:** 8e30d4aa36061f0e3961439c3fa4665bb72d1ed0
**Base ref:** refs/heads/main
**Spec hash:** bac9feefa50e9e07ac80b644186ee09846029e0f06645c821e01903226ebd4ed
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-24T20:57:59Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-24T20:59:53Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

### Handoff

Review the active spec and the complete `8e30d4aa36061f0e3961439c3fa4665bb72d1ed0..f3f5038571245c954ad4eba1dbca64be1d5f5894` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

### Commands

- `bundle exec rspec`: pass (10 examples, 0 failures, including headless-Chrome system specs)
- `bin/rubocop`: pass (36 files, no offenses)
- `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`: pass (0 warnings, 0 errors)
- `bin/bundler-audit check` (local advisory DB, no update): pass (no vulnerabilities)
- `bin/rails credentials:show | grep -c '^active_record_encryption:'`: pass (1 block; 3 expected subkey names present; values not displayed)
- `bin/rails runner` (development) all three Active Record Encryption keys present: pass (true)
- `RAILS_ENV=production APP_HOST=nodeva.example.test bin/rails runner ...`: pass (force_ssl true, hosts ["nodeva.example.test"], mailer {host, protocol: "https"})
- `RAILS_ENV=production APP_HOST= bin/rails runner ...`: pass (refuses to boot with the APP_HOST message)
- `RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails runner 'puts :ok'`: pass (ok)
- `git check-ignore config/master.key`: pass (ignored)
- `bin/importmap audit`: unavailable (network-backed; not run without approval)
- `bin/ci`: unavailable (not run; it re-runs bin/setup and the network-backed importmap audit; its remaining steps were run individually above)

### Evidence

- Preconditions: HEAD = target, merge-base(main, HEAD) = base, spec SHA-256 matches, only blueprint/context/review.md dirty; spec is tracked so no snapshot applies.
- Delta matches the spec contracts: generators initializer (uuid), implicit_order_column, Pacific/Auckland plus en-NZ i18n with en fallbacks, production fallbacks line removed, en-NZ.yml formats, CSP directives and per-request SecureRandom nonce on script-src only, assume_ssl/force_ssl, /up excluded from SSL redirect and host authorization, hosts from APP_HOST, mailer URL options, APP_HOST boot guard with SECRET_KEY_BASE_DUMMY bypass (Dockerfile:55 uses it inline only).
- Layout uses csp_meta_tag and javascript_importmap_tags; no inline scripts or style attributes in app/views; system spec proves importmap scripts execute under the enforced policy.
- Docs (decisions ADR-028, deployment §4, project-plan P1-03/P1-04) match the built config.

### Findings

- None

### Remaining risk

- `bin/importmap audit` not run (network-backed); JS dependency advisories unchecked in this pass.
- `bin/ci` not run as a whole; its individual local steps passed.
- If SECRET_KEY_BASE_DUMMY were ever set at runtime without APP_HOST, config.hosts would be empty (host checks off) and mailer host nil; today it is only set inline in the Docker asset build.
- config/deploy.yml does not set APP_HOST yet (out of scope, OD-01/OD-02/P8-05); a Kamal deploy will refuse to boot until it does.
- Real HTTPS, proxy and Host-header behaviour not proven locally (deferred to P8 per spec).

## Try it now

1. Run `bin/rails runner 'puts I18n.l(Date.today, format: :long), Time.zone.name'`. It prints today in NZ format (for example `25 October 2026`), then `Pacific/Auckland`.
2. Run `RAILS_ENV=production bin/rails runner 'p 1'`. It stops with "APP_HOST must be set in production…".
3. Run `bin/dev`, open http://localhost:3000, and in DevTools → Network check that the response has a `Content-Security-Policy` header with `script-src 'self' 'nonce-…'`, and that the console shows no CSP errors.
