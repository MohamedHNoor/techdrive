# Feature: RSpec test suite and CI

**From build-plan:** feature 1
**Build attempt:** 1
**Branch:** feature/rspec-test-suite-and-ci
**Status:** verified

## Goal

Give the project a working RSpec test command so every later feature has a real
test gate. The suite should run locally, through `bin/ci`, and in GitHub
Actions against PostgreSQL. Task P1-02 in `docs/project-plan.md`, ADR-002.

## In scope

- Gems:
  - Replace the bare top-level `gem "rspec"` with `rspec-rails` and
    `factory_bot_rails` in the `:development, :test` group.
  - Add a `:test` group with `capybara`, `selenium-webdriver` and `webmock`.
  - Update `Gemfile.lock` with `bundle install`.
- `bin/rails generate rspec:install` (`.rspec`, `spec/spec_helper.rb`,
  `spec/rails_helper.rb`), configured as described under Data / contracts.
- `spec/support/` loaded by `rails_helper.rb`, plus an empty `spec/factories/`
  kept with `.keep`.
- Smoke specs against what exists today:
  - a request spec for `GET /up` and `GET /`
  - one system spec that visits `/` in headless Chrome
- `config/ci.rb`: add a test-database step and a spec step to `bin/ci`.
- `.github/workflows/ci.yml`: add a `test` job with a PostgreSQL service. Keep
  the existing `scan_ruby`, `scan_js` and `lint` jobs unchanged.
- `AGENTS.md` Commands: replace the "No test command is configured yet"
  paragraph with the real test commands.
- `docs/project-plan.md`: tick P1-02 and note the deferred Pundit matchers.

## Out of scope

- **Pundit matchers.** P1-02 lists them, but Pundit is installed in feature 6
  (P1-10). Its `permit` matcher is wired there.
- **The shared spec world** (`spec/support/world.rb`). It needs users and
  organisations from features 5 and 6 (P1-07).
- **Other test tooling:** axe-core, the Stripe signature helper and Action
  Mailer `preview_paths`. Each comes with the feature that needs it.
- **The `:concurrency` tag** that turns off transactional fixtures. It arrives
  with the first concurrency spec.
- **Coverage and lint add-ons:** SimpleCov and `rubocop-rspec` are not gates
  (testing-strategy §1).
- **A `Verify` command**, a `verify.yml` workflow and a pre-push hook belong to
  `/ci`. This feature extends the existing `ci.yml` only.
- **App code:** no changes to app controllers, views or routes.
  `PagesController` stays until feature 6.

## Build loop

`workflow.stepReview` is `feature`, so implement all steps and then present one
review packet. `checkpointCommits` is `disabled`, so make no step commits.
`/complete` makes the single feature commit.

## Build steps

- [x] 1. **Gems and RSpec install.**
  - Edit the Gemfile as listed in scope and run `bundle install`.
  - Run `bin/rails generate rspec:install`.
  - Done when: `bundle exec rspec` exits non-zero with "No examples found"
    (`fail_if_no_examples` is on), and `bin/rubocop` passes on the generated
    files.
- [x] 2. **RSpec configuration.** Configure `rails_helper.rb` and
  `spec/support/` as described under Data / contracts.
  - Done when: `bundle exec rspec` still fails only with "No examples found",
    with no load errors.
- [x] 3. **Smoke specs.**
  - Add `spec/requests/smoke_spec.rb`:
    - `/up` returns 200.
    - `/` returns 200 with the HTML layout.
  - Add `spec/system/smoke_spec.rb`: visiting `/` shows the page heading.
  - If the system spec fails because the Tailwind build output is missing, add
    `bin/rails tailwindcss:build` where the specs run. Do not commit build
    output.
  - Done when all three commands pass, with the output recorded:
    - `bundle exec rspec`
    - `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"`
    - `bundle exec rspec spec/system`
- [x] 4. **bin/ci step.** In `config/ci.rb`, after the security steps:
  - add `step "Tests: Prepare database", "bin/rails db:test:prepare"`
  - add `step "Tests: RSpec", "bundle exec rspec"`
  - Done when: `bin/ci` runs locally and every step passes. If a step that
    already existed fails, report it and do not fix it here.
- [x] 5. **GitHub Actions test job.** Add a `test` job to `.github/workflows/ci.yml`:
  - `postgres` service with a health check.
  - `DATABASE_URL` set to `postgres://postgres:postgres@localhost:5432` and
    `RAILS_ENV=test`.
  - Install `libpq-dev` if needed.
  - `ruby/setup-ruby@v1` with `bundler-cache: true`.
  - Run `bin/rails db:test:prepare`, then `bundle exec rspec`.
  - On failure, upload `tmp/capybara` screenshots with
    `actions/upload-artifact@v4`.
  - Permissions: `contents: read`.
  - Done when the YAML parses (`ruby -ryaml -e 'YAML.load_file(".github/workflows/ci.yml")'`).
    The remote run is not observable before pushing, so the review packet must
    say it was not run.
- [x] 6. **Docs.**
  - Update the `AGENTS.md` Commands section with the commands under Testing,
    and remove the "tests are not a gate" text.
  - Tick P1-02 in `docs/project-plan.md` and add a one-line note that Pundit
    matchers move to P1-10.
  - Done when: `AGENTS.md` lists commands that were all run successfully in
    steps 3 and 4.

## Files / areas

- `Gemfile`, `Gemfile.lock`
- `.rspec`, `spec/spec_helper.rb`, `spec/rails_helper.rb`
- `spec/support/` (`factory_bot.rb`, `webmock.rb`, `system.rb`, or a single
  file if that is clearer)
- `spec/factories/.keep`
- `spec/requests/smoke_spec.rb`
- `spec/system/smoke_spec.rb`
- `config/ci.rb`, `.github/workflows/ci.yml`
- `AGENTS.md`, `docs/project-plan.md`

## Data / contracts

There are no migrations and no persisted data. The configuration contract:

- **`spec_helper.rb`:**
  - `config.fail_if_no_examples = true`
  - keep the generator defaults for `expect` syntax and
    `verify_partial_doubles`
- **`rails_helper.rb`:**
  - `abort` if `Rails.env.production?`
  - `use_transactional_fixtures = true`
  - `infer_spec_type_from_file_location!`
  - `filter_rails_from_backtrace!`
  - `ActiveRecord::Migration.maintain_test_schema!`
  - require every file in `spec/support/**/*.rb`
- **Support files:**
  - **FactoryBot:** include `FactoryBot::Syntax::Methods`.
  - **Time:** include `ActiveSupport::Testing::TimeHelpers`.
  - **WebMock:** `WebMock.disable_net_connect!(allow_localhost: true)`, so
    Capybara and Selenium can reach the local server.
  - **System specs:** `driven_by :selenium, using: :headless_chrome,
    screen_size: [1400, 1400]` in a `before(:each, type: :system)` block.
    Mobile-width checks come in later features.
- **Default output:** `.rspec` contains `--require spec_helper`.

## Testing

| Purpose | Command |
|---|---|
| Everything | `bundle exec rspec` |
| All but system specs | `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"` |
| System specs | `bundle exec rspec spec/system` |
| Local CI | `bin/ci` |

Evidence the review packet must show:

- each command above was run, with its result
- the empty-suite run fails
- the YAML parse check
- that the GitHub Actions job was **not** run remotely

Chrome is installed locally. PostgreSQL is running on the local socket.

## Notes for the AI

- Use Context7 for current `rspec-rails` (Rails 8.1 support), Capybara and
  WebMock setup before editing.
- Don't pin gem versions unless needed for Rails 8.1. Leave the resolved
  versions to `Gemfile.lock`.
- `rubocop-rails-omakase` style applies to `spec/` too (spaces inside array
  brackets). Run `bin/rubocop -a` on the new files.
- Never commit `tmp/capybara` screenshots or Tailwind build output.
  `/tmp/*` is already ignored.
- No AI attribution in any commit (AGENTS.md).

## Implementation notes

- `db/schema.rb` (empty, version 0) was generated with `bin/rails db:schema:dump`.
  `bin/rails db:test:prepare` refuses to run without it, and that blocked the
  step 4 and step 5 gates. Feature 2's first migration will update it.
- Spec types are declared explicitly (`type: :request`, `type: :system`)
  instead of using `infer_spec_type_from_file_location!`. rspec-rails 8 marks
  the inference as legacy and slated for removal.
- No Tailwind build step was needed. The request specs pass without
  `app/assets/builds/tailwind.css`, and the system spec only asserts markup.
- `AGENTS.md` names `bundle exec rspec spec/system` as the `Browser tests`
  command, so `/check` can reuse it.



<!-- blueprint:completion {"schemaVersion":2,"specBytes":8214,"specSha256":"e4dfc164ebe06dd27518e2ea6888ad612812c18197ce90bb0c0667a2976efc72","branch":"refs/heads/feature/rspec-test-suite-and-ci","head":"827b6f8ccb5b83ec2e5e124abc37a500e9f50f10","baseRef":"refs/heads/main","baseCommit":"827b6f8ccb5b83ec2e5e124abc37a500e9f50f10","sourceTree":"7f4bc39bddac915fdb44a0e5f8b9c3e3b3a47952","landing":"local-merge","absentOptional":[]} -->

## Try it now

1. Run `bundle exec rspec` from the project root. Expect `3 examples, 0 failures`.
2. Run `bundle exec rspec spec/system`. Chrome runs headless and ends with `1 example, 0 failures`.
3. Run `bin/ci`. Every step shows a check mark, ending with "Tests: RSpec passed".
