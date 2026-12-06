# Fix: Rename the app to TechDrive and repair CI

**Type:** Fix
**Status:** verified
**Branch:** fix/rename-the-app-to-techdrive-and-repair-ci

## The problem

**CI is red on `main`.** GitHub Actions run 47711054165 (`feat: sitemap`,
a0dad4a) fails two of its four jobs. The same failures block every open
Dependabot PR.

- **scan_ruby:** `bin/bundler-audit` reports image_processing 1.14.0 with two
  Critical advisories:
  - GHSA-jm85-wxjw-3vv5: code execution through operation dispatch; fixed in
    2.0.3.
  - GHSA-v99p-m5vm-fqqc: command execution through MiniMagick option names;
    fixed in 2.0.1.

  `bin/ci` fails locally for the same reason.
- **test:** 17 of 677 examples fail in CI, though all pass locally. There are
  two causes:
  - **16 system specs render unstyled.** Backgrounds are transparent, drawers
    and menu buttons are visible, and the attach button shows. tailwindcss-rails
    builds the CSS only by enhancing `test:prepare`, but the workflow and
    `config/ci.rb` run `bin/rails db:test:prepare` and then `bundle exec rspec`,
    so `app/assets/builds/tailwind.css` (git-ignored) never exists in CI.
    Locally it is left over from `bin/dev`, so a fresh clone would fail too.
  - **`spec/models/page_section_spec.rb:96` expects
    `ActiveRecord::InvalidForeignKey`.** The workflow's unpinned `postgres`
    service image is now PostgreSQL 19.0, while local development runs 14.19.
    On 19, deleting a row referenced by an `ON DELETE RESTRICT` key raises
    SQLSTATE 23001 (`PG::RestrictViolation`). Rails 8.1.4 maps only 23503 to
    `InvalidForeignKey`, so the error arrives as a plain
    `ActiveRecord::StatementInvalid`. The constraint still works; only the
    error class differs.

**The app still carries its working name.** The product is TechDrive at
techdrive.dev, but 51 tracked files outside `blueprint/history/` still say
Nodeva:

- **App identity:** the Rails module `NodevaDigitalApp`, the databases
  `nodeva_digital_app_*`, the Kamal service, image and volume, Dockerfile
  comments, the `nodeva:create_admin` rake task, README, AGENTS.md and
  CLAUDE.md.
- **Code identifiers:** `NodevaFormBuilder`, the daisyUI themes `nodeva-dark`
  and `nodeva-portal`, and the content images `db/content/images/nodeva-*.jpg`.
- **Docs and plans:** `docs/`, `design.md`, `db/content/README.md`, both
  Blueprint plans and the overview, including the open domain decision (OD-02).
- **Spec data:** `nodeva.example` addresses and `nodeva` social links.
- **Contact email:** the content script's default is `info@techdrive.co.nz`.

## The fix

### CI

- **Build the CSS before the specs, in both gates.** Add a
  `bin/rails tailwindcss:build` step after the test database is prepared, in
  `.github/workflows/ci.yml` (test job) and in `config/ci.rb`
  ("Tests: Build CSS"), and update the "Tests are a gate" line in AGENTS.md.
  The spec suite then never depends on a leftover build.
- **Pin the CI database to `postgres:19`**, the major the job already runs. A
  future major then arrives as a deliberate change instead of silently, as
  this one did. Production's version is open with hosting (OD-01).
- **Make the foreign-key spec version-neutral.** It asserts that the database
  refuses the delete, and accepts either 23503 (`PG::ForeignKeyViolation`, up
  to 18) or 23001 (`PG::RestrictViolation`, 19), through
  `ActiveRecord::StatementInvalid` and its `cause`. It must not accept any
  other error. No schema change: the project keeps RESTRICT keys. No app code
  rescues `InvalidForeignKey` today. Code that later needs to catch an in-use
  delete must rescue the same way.
- **Upgrade image_processing** to `~> 2.0, >= 2.0.3`, and add `ruby-vips`
  directly to the Gemfile. 2.0 made it a soft dependency, and Active Storage
  uses the vips processor under `load_defaults 8.1`. `mini_magick` is not
  used and drops out.
  - Active Storage 8.1.4.1's transformer still calls
    `source → loader → convert → apply → call`, which 2.x keeps.
  - 2.0 turns off post-resize sharpening by default. The only variant in the
    app is the rich-text blob preview (`resize_to_limit`), so thumbnails may
    look marginally softer. Accept that.

### Rename

Rename everything to TechDrive (owner decision, 2026-12-07). Afterwards
`nodeva` appears only in `blueprint/history/`, whose archives are never edited.

| Thing | From | To |
|---|---|---|
| Rails module | `NodevaDigitalApp` | `TechDrive` |
| Databases | `nodeva_digital_app_{development,test,production,production_cache,production_queue,production_cable}` | `techdrive_{...}` |
| Production DB user and password env var | `nodeva_digital_app`, `NODEVA_DIGITAL_APP_DATABASE_PASSWORD` | `techdrive`, `TECHDRIVE_DATABASE_PASSWORD` |
| Kamal service, image, volume | `nodeva_digital_app`, `nodeva_digital_app_storage` | `techdrive`, `techdrive_storage` |
| Rake task | `nodeva:create_admin` (`lib/tasks/nodeva.rake`) | `techdrive:create_admin` (`lib/tasks/techdrive.rake`) |
| Form builder | `NodevaFormBuilder` (`app/form_builders/nodeva_form_builder.rb`) | `TechDriveFormBuilder` (`app/form_builders/tech_drive_form_builder.rb`) |
| daisyUI themes | `nodeva-dark`, `nodeva-portal` | `techdrive-dark`, `techdrive-portal` |
| Content images | `db/content/images/nodeva-<key>.jpg` | `db/content/images/techdrive-<key>.jpg` |
| Content contact email default | `info@techdrive.co.nz` | `info@techdrive.dev` |
| Spec addresses and links | `nodeva.example`, `.../nodeva` | `techdrive.example`, `.../techdrive` |

Domain:
- techdrive.dev resolves OD-02.
- The domain still reaches the app only through `APP_HOST`, which keeps the
  decision log's "no hardcoded domain" rule. The production error example
  becomes `techdrive.dev`.
- Kamal's proxy host and `APP_HOST` value are not set here. Hosting (OD-01) is
  still open, so they belong to feature 46.
- The email sending domain (OD-03) and `MAIL_FROM` stay open.

### Must not break

- **Local development data:** the 3 users, 7 services and 7 pages. The local
  databases are renamed in place, not recreated.
- **Every existing spec's intent:** only names, test data and the one
  error-class expectation change.
- **The rendered site:** it already says TechDrive, so visible output is
  unchanged apart from theme attribute names.
- **WCAG contrast:** the contrast spec still covers both themes.

### Out of scope

- Renaming the project folder `nodeva-digital-app`. That's outside the
  repository; you can do it yourself.
- Upgrading local Postgres 14, which is past end of life. Worth doing, but
  it's your machine.
- Kamal and hosting setup, and the stale palette and font bullets in
  project-plan section 7 (pre-V2).
- Merging or rebasing the open Dependabot PRs. They go green once `main` is
  fixed.
- Any edit to `blueprint/history/`.

## Build steps

- [x] 1. **CI test job: CSS build, pinned Postgres, version-neutral FK spec.**
   Make the CSS-build changes in `.github/workflows/ci.yml`, `config/ci.rb`
   and AGENTS.md, pin `image: postgres:19`, and rewrite the expectation in
   `spec/models/page_section_spec.rb:96-101`.
   Done when:
   - With `app/assets/builds/tailwind.css` moved aside, `bundle exec rspec
     spec/system/public_layout_spec.rb` fails as in CI (reproducing the cause).
   - `bin/rails tailwindcss:build && bundle exec rspec spec/system` then
     passes.
   - `bundle exec rspec spec/models/page_section_spec.rb` passes on local
     Postgres 14.
   - If Docker is available, the same model spec passes against a throwaway
     `postgres:19` container (via `DATABASE_URL`). Otherwise that proof waits
     for the CI run after push.

- [x] 2. **Upgrade image_processing.** Change the Gemfile constraint, add
   `ruby-vips`, and run `bundle install`.
   Done when:
   - `bin/bundler-audit` reports no vulnerabilities.
   - Gemfile.lock has image_processing ≥ 2.0.3 and no `mini_magick`.
   - A `bin/rails runner` smoke test makes a `resize_to_limit` variant of one
     content image through Active Storage with the local libvips.
   - `bundle exec rspec` passes.

- [x] 3. **App identity and databases.**
   - Rename the module in `config/application.rb`.
   - Rename the database names, user and password env var in
     `config/database.yml`.
   - Rename the service, image, volume and db-accessory comment in
     `config/deploy.yml`.
   - Update the Dockerfile comments and the `APP_HOST` example in
     `config/environments/production.rb`.
   - Move `lib/tasks/nodeva.rake` to `lib/tasks/techdrive.rake` with namespace
     `techdrive`, and update the task name in `app/models/staff_membership.rb`,
     `app/services/staff/create_first_admin.rb` and `db/seeds.rb`.
   - Then, with `bin/dev` stopped and no open connections, rename the local
     databases in place:
     `ALTER DATABASE nodeva_digital_app_development RENAME TO techdrive_development`,
     and the same for `_test`.

   Done when:
   - `bin/rails runner` against `techdrive_development` reports 3 users,
     7 services and 7 pages.
   - `bin/rails -T techdrive` lists `techdrive:create_admin`.
   - `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"` passes.

- [x] 4. **Code identifiers, content and spec data.**
   - Rename `NodevaFormBuilder` (class, file, spec file and comments, the
     `default_form_builder` in `ApplicationController`, and the comment in
     `config/application.rb`).
   - Rename the themes in `app/assets/tailwind/application.css`, the four
     layouts and `layouts/shared/_app_shell.html.erb`.
   - `git mv` the eight content images to `techdrive-*.jpg` and update
     `db/content/populate.rb`.
   - Set the script's contact email default to `info@techdrive.dev`, and change
     the local development `SiteSetting.contact_email` from
     `info@techdrive.co.nz` to `info@techdrive.dev` (only if it still holds the
     old value).
   - Update spec data and theme expectations.

   Done when:
   - `bin/rails tailwindcss:build` succeeds.
   - The full `bundle exec rspec`, including system specs and
     `spec/design/theme_contrast_spec.rb`, passes.
   - The home page HTML carries `data-theme="techdrive-dark"`.

- [x] 5. **Docs, plans and overview.**
   - Replace the name in `README.md`, `AGENTS.md` ("TechDrive - a Rails 8.1 web
     application."), `CLAUDE.md`, `docs/*.md` (PRD included), `design.md` and
     `db/content/README.md`.
   - Project plan:
     - Section 1 names TechDrive and its domain techdrive.dev.
     - Section 7's theme bullet names `techdrive-dark` and `techdrive-portal`
       as they exist now.
     - Section 8 records the domain.
     - Section 10 moves OD-02 to "Resolved".
   - `docs/decisions.md` marks OD-02 decided: techdrive.dev, through `APP_HOST`.
   - In the build plan, completed items 3 and 3a say "dark and light themes"
     instead of naming the old themes (no wording or status change otherwise).
   - Rerun `/overview`.

   Done when:
   - `git grep -i nodeva -- . ':!blueprint/history'` returns nothing.
   - The overview fingerprint matches the plans.
   - `bin/ci` passes every step, gem audit included.

- [x] 6. **README for non-developers, with a home page screenshot.** Added
   2026-12-07 at the owner's request.
   - Rewrite `README.md` in plain language: what TechDrive is, who uses it,
     what works today and what is coming (from the build plan). End with a
     short "For developers" section: requirements, setup, everyday commands,
     tests and where the detailed docs live.
   - Capture the home page from development data at 1440×900 with headless
     Chrome into `docs/images/home-page.png`, without leaving a server
     running, and show it near the top of the README.

   Done when:
   - Every image and link in the README resolves to a file in the repository.
   - Its commands and versions match `AGENTS.md` and `.ruby-version`.
   - `bin/ci` passes.

- [x] 7. **Repair independent-review findings F-34 and F-35.** Added
   2026-12-07 after the review of checkpoint `3cb2a46` requested changes.
   - F-34 (P1): load `ruby-vips` only when an image is processed
     (`require: false` in the Gemfile), so the app boots without libvips as it
     did before this fix. The README lists libvips as a requirement for image
     resizing.
   - F-35 (P3): the README says CI runs on every pull request and every push
     to `main`, matching `.github/workflows/ci.yml`.

   Done when:
   - The test environment boots with libvips unreachable, and failed to before
     the change.
   - A `resize_to_limit` variant of `spec/fixtures/files/pixel.png` still
     processes through Active Storage's transformer when libvips is present.
   - `Gemfile.lock` is unchanged by the edit and `bin/ci` passes.

## Verify

- Each step's done-when, then a fully green `bin/ci`.
- After `/complete` lands it on `main` and you approve the push, the GitHub
  Actions run for that commit passes all four jobs: scan_ruby, scan_js, lint
  and test. This is the only proof on PostgreSQL 19 if Docker wasn't
  available in step 1.
- Manual: start `bin/dev`, sign in at http://localhost:3000/login with your
  existing development account (your data survived the rename), then open
  `/admin`. The page looks the same as before, and the page source shows
  `data-theme="techdrive-dark"`.

## Notes for the AI

- Do the CI steps first, so steps 3–5 are checked against a gate that can go
  green.
- Rails derives the default session cookie name from the module name, so
  `TechDrive` signs out every existing local session once. Production has no
  users yet. Do not add a session_store override to keep the old cookie name.
- `ALTER DATABASE ... RENAME` fails while any connection is open. Check
  `pg_stat_activity` first and ask the user to stop `bin/dev` rather than
  terminating their connections.
- Moving `app/assets/builds/tailwind.css` aside in step 1 is safe, because the
  file is generated and git-ignored. Rebuild it before moving on.
- A Docker check in step 1 must use a throwaway container and its own
  `DATABASE_URL`. Never point it at the development database.
- Zeitwerk maps `TechDriveFormBuilder` to `tech_drive_form_builder.rb`.
- Use `git mv` for renamed files so history follows them.
- Leave `blueprint/history/` and the folder name alone. Never push from
  `/implement`.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":14256,"specSha256":"5dae7de7fe54380c78766ad61090dd9c3315d11cc0f77e6bbd5561de3a360267","branch":"refs/heads/fix/rename-the-app-to-techdrive-and-repair-ci","head":"474e8aa21d7a36bebc713e49d0c2cba0a8784d79","baseRef":"refs/heads/main","baseCommit":"a0dad4a4d3cfe56f8f1ea9e18579a78272a059b0","sourceTree":"57469b49b2828cfd34f988bece9576cb7abd5c91","landing":"local-merge","absentOptional":[]} -->

## Findings

### rename-the-app-to-techdrive-and-repair-ci/F-34 [P1] closed - The direct ruby-vips Gemfile entry makes libvips a boot requirement that the CI test job does not install

**File:** Gemfile:45 (also .github/workflows/ci.yml:91, README.md:123-127)
**Found:** 2026-12-07 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** `gem "ruby-vips", "~> 2.3"` has no `require: false`, so `Bundler.require` (`config/application.rb:19`) loads `ruby-vips.rb`, which requires `vips.rb`, whose line 48 calls `ffi_lib` for libvips while the app boots. At the base (a0dad4a) ruby-vips was only a transitive dependency and image_processing 1.14 autoloads its processors, so the app booted without libvips. Active Storage 8.1.4.1 loads ruby-vips itself in `after_initialize` and tolerates a missing libvips with a warning, but `Bundler.require` fails before that runs. A scratch probe outside the repo made libvips unreachable (emptied FFI's library search path) and booted the test environment. It raised `Bundler::GemRequireError` ("There was an error while trying to load the gem 'ruby-vips'", "Could not open library 'vips.42'") from `config/application.rb:19`. Under the same probe, `image_processing` and `active_storage/vips` loaded (`VIPS_AVAILABLE=false`). The CI test job installs only `libpq-dev`, and libvips is not in GitHub's standard Ubuntu runner package set (not verifiable offline). Unless the runner happens to provide `libvips.so.42`, `bin/rails db:test:prepare` fails before any spec runs, so the test job stays red and the fix's own Verify (all four jobs green) fails. Regardless of the runner, a fresh development machine without libvips can no longer run `bin/setup` or any `bin/rails` command, while the README requirements list only Ruby, PostgreSQL and Chrome. Production is unaffected: the Dockerfile installs libvips in both stages.
**Suggested fix:** Change the line to `gem "ruby-vips", "~> 2.3", require: false`. The gem stays in the bundle, so Active Storage still loads it lazily for variants and analysis, and boot no longer depends on libvips, as at the base. This still satisfies the spec's "add ruby-vips directly to the Gemfile". Add libvips to the test job's `apt-get install` only if CI should also process images. Re-run step 2's `resize_to_limit` smoke test locally, and confirm on the CI run. No current requirement is lost.
**Resolution:** Fixed in step 7: `gem "ruby-vips", "~> 2.3", require: false`, and the README lists libvips as a requirement for image resizing. `Gemfile.lock` is unchanged. A scratch boot probe with FFI's library search path emptied failed with `Bundler::GemRequireError` before the change and booted after it, without loading Vips. With libvips present, a `resize_to_limit` transform of `spec/fixtures/files/pixel.png` through `ActiveStorage::Transformers::Vips` still processes (Vips 8.18.7). CI is left without libvips, because no spec processes images. Re-reviewed 2026-12-07 by /audit independent (target 474e8aa): closed. `Gemfile:46` now reads `gem "ruby-vips", "~> 2.3", require: false`, and `Gemfile.lock` is unchanged from 3cb2a46. A scratch probe outside the repo blocked every vips/glib `ffi_lib` call and booted the test environment: it booted, with `ActiveStorage::VIPS_AVAILABLE` false, `Vips` not loaded and a nil variant transformer, so Active Storage 8.1.4.1's own `rescue LoadError` path handles the missing library instead of `Bundler.require`. A second probe with libvips present ran a `resize_to_limit: [10, 10]` transform of `spec/fixtures/files/pixel.png` through `ActiveStorage::Transformers::Vips` (Vips 8.18.7). No app, config or spec code references `Vips` directly, `README.md:127` lists libvips as optional for boot, and the full suite passes (677 examples, 0 failures). The repair introduced no new defect.

### rename-the-app-to-techdrive-and-repair-ci/F-35 [P3] closed - The README says CI runs on every push, but it runs only on pushes to main and on pull requests

**File:** README.md:163 (also .github/workflows/ci.yml:3-6)
**Found:** 2026-12-07 by /audit independent (scope: current; lens: quality)
**Why it matters:** Step 6 asks the README's developer section to match the project. It says "GitHub Actions runs the same checks on every push and pull request", but `ci.yml` triggers on `pull_request` and on `push` to `main` only. A pushed work branch without a pull request runs no checks, so a developer could take it as checked when it was not.
**Suggested fix:** Say "on every pull request and every push to `main`". No current requirement is lost.
**Resolution:** Fixed in step 7: the README now says GitHub Actions runs "on every pull request and every push to `main`", matching the `on:` block in `.github/workflows/ci.yml`. Re-reviewed 2026-12-07 by /audit independent (target 474e8aa): closed. `README.md:164-166` says "on every pull request and every push to `main`", which matches `on: pull_request` and `push: branches: [ main ]` in `.github/workflows/ci.yml:3-6`, and the jobs it lists (security scans, style check, test suite on PostgreSQL 19) match the workflow's four jobs and its `postgres:19` service. The repair introduced no new defect.

## Independent review

**Status:** passed
**Target commit:** 474e8aa21d7a36bebc713e49d0c2cba0a8784d79
**Base commit:** a0dad4a4d3cfe56f8f1ea9e18579a78272a059b0
**Base ref:** main
**Spec hash:** 5dae7de7fe54380c78766ad61090dd9c3315d11cc0f77e6bbd5561de3a360267
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-06T23:26:13Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-06T23:31:44Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

### Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 --untracked-files=all`, `git diff --name-only <target>`: pass (HEAD = target, merge base = base, spec hash matches, spec is tracked with no snapshot, only `blueprint/context/review.md` and `blueprint/context/findings.md` differed)
- `git diff -M a0dad4a..474e8aa` (66 files, 2 commits): reviewed in full, excluding the review and findings files
- `git grep -i nodeva 474e8aa -- . ':!blueprint/history'`: pass (matches only in the active spec, which describes the rename and is archived by `/complete`)
- Overview fingerprint recomputed from `blueprint/project-plan.md` + NUL + normalized `blueprint/build-plan.md`: pass (`69e2fa3c...` matches the marker)
- `bin/rubocop`: pass (215 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 warnings)
- `bin/bundler-audit`: pass (no vulnerabilities; local advisory DB dated 2026-12-03, no update fetched)
- `bin/rails db:test:prepare`: pass (local PostgreSQL 14)
- `bin/rails tailwindcss:build`: pass
- `bundle exec rspec`: pass (677 examples, 0 failures, no pending)
- Scratch boot probe outside the repo (`bundle exec ruby <probe>`, every vips/glib `ffi_lib` call blocked, `RAILS_ENV=test`): pass (booted; `VIPS_AVAILABLE=false`, `Vips` not loaded, nil transformer)
- Scratch transform probe outside the repo (`resize_to_limit: [10, 10]` on `spec/fixtures/files/pixel.png` via `ActiveStorage.variant_transformer`): pass (`ActiveStorage::Transformers::Vips`, Vips 8.18.7)
- `bin/importmap audit`: unavailable (not run; it queries the npm registry and importmap is unchanged in this delta)
- PostgreSQL 19 test run: unavailable (Docker is not running locally)

### Evidence

- CI: `.github/workflows/ci.yml` adds `bin/rails tailwindcss:build` between `db:test:prepare` and `rspec` and pins `postgres:19`; `config/ci.rb` adds "Tests: Build CSS" in the same position. Installed tailwindcss-rails enhances only `test:prepare`, so the explicit step is what puts the CSS in place. `Gemfile.lock` PLATFORMS and `tailwindcss-ruby` include `x86_64-linux-gnu`.
- FK spec (`spec/models/page_section_spec.rb:96-105`): expects `ActiveRecord::StatementInvalid` whose `cause` is `PG::ForeignKeyViolation` or `PG::RestrictViolation`, so any other error still fails. `InvalidForeignKey` subclasses `StatementInvalid`, so 14 passes. No app code rescues `InvalidForeignKey`, and no other spec expects it. No schema change.
- image_processing 2.3.1 replaces 1.14.0, `mini_magick` is gone, and bundler-audit is clean. Active Storage 8.1.4.1 loads `ruby-vips` itself in `active_storage/vips`, calls `Vips.block_untrusted(true)` and keeps the `source.loader.convert.apply.call` chain. No initializer re-enables untrusted loaders. The only variant is the rich-text blob preview (`app/views/active_storage/blobs/_blob.html.erb:3`).
- Rename: module `TechDrive`, databases, production DB user and password env var, Kamal service, image, volume and accessory comment, the rake task and its three callers, `TechDriveFormBuilder` (class, file, spec, default builder, comments), the themes across the CSS, the four layouts and the app shell, and all eight content images (all seven populate keys resolve). Nothing derives behaviour from `Rails.application.name` or the module name. Auth uses `cookies.signed[:session_id]`, not the session-store key.
- Docs: README links and image resolve. Its commands match AGENTS.md, Ruby 3.4.13 matches `.ruby-version`, and its claims match the code: seeds, `tmp/mails`, `ABSOLUTE_LIMIT = 30.days`, reactivation, privacy/terms routes and build-plan status. The screenshot shows only labelled example data. OD-02 is resolved consistently across the project plan, decisions, overview and `production.rb` (still through `APP_HOST`).
- Ledger: F-34 and F-35 repairs are in this delta and were re-verified, so both moved to `closed`. Open P2/P3 findings F-18 to F-33 predate the base and were not re-reviewed. The delta touches some of their files only for renames.

### Findings

- None new
- F-34 [P1] closed: ruby-vips is `require: false`, the app boots without libvips and variants still process with it
- F-35 [P3] closed: README CI triggers match `.github/workflows/ci.yml`
- No P0 or P1 finding is `open` or `fixed`

### Remaining risk

- PostgreSQL 19 run unavailable: the FK spec and the full suite were run only on local PostgreSQL 14. The spec's own Verify (all four GitHub Actions jobs green after push) remains the only PostgreSQL 19 proof.
- `bin/importmap audit` unavailable (network); importmap files are unchanged in this delta.
- `bin/ci` was not run as a whole because its setup step prepares the development database; its RuboCop, gem audit, Brakeman, test-database, CSS build and RSpec steps were run individually and passed.
- Unverified: whether GitHub's Ubuntu runner ships libvips. Boot no longer depends on it, and no spec processes a variant.
- Local development data surviving the in-place database rename (spec "Must not break") is runtime state outside the repository and was not checked; Check was not required.
- Dashboard activity (`blueprint/.state/run.json`) was not written because this reviewer was limited to the findings and review files.

## Try it now

Run or do:

```sh
bin/rails runner 'puts Rails.application.class.module_parent_name, ActiveRecord::Base.connection.current_database'
```

Expected:

```
TechDrive
techdrive_development
```

This proves:

The app's Rails module is now `TechDrive`, and development runs against the
renamed `techdrive_development` database.
