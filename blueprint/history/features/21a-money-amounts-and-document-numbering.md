# Feature: Money, amounts and document numbering

**From build-plan:** feature 21a
**Build attempt:** 1
**Status:** verified
**Branch:** feature/money-amounts-and-document-numbering

## Goal

Lay the groundwork that proposals (21b to 21d) and, later, invoices,
receipts and credit notes (P6) build on:

- one way to show money: `NZD 1,250.00`, always with the currency code;
- one rounding rule for cents: round half up, never through a float;
- one rule for a client's default currency: `NZ` gives NZD, anything else
  gives USD (A-03);
- document numbers like `PRO-2026-0001`. They are never duplicated, even when
  two people issue at the same moment, and an issue that fails consumes no
  number (ADR-014).

Nothing new appears on screen in this feature. No screen shows an amount until
21b, and nothing issues a numbered document until feature 22. This is P3-01
(money helper, amount component, rounding) and P3-09 (document numbering) in
`docs/project-plan.md`.

## In scope

- **`Currency`** (`app/models/currency.rb`), a plain module like `Country`:
  - `Currency::CODES`, `%w[ NZD USD ]` (ADR-004, A-02);
  - `Currency.default_for(country)` (A-03).
- `ClientOrganization` and its form use `Currency` instead of their own copies of
  the list and the NZ rule. Behaviour, messages and hint text stay exactly the
  same.
- **`Rounding.half_up(value)`** (`app/models/rounding.rb`). It turns an exact
  Integer, Rational or BigDecimal into whole cents. A Float is refused.
- **`money(cents, currency)`** (`app/helpers/money_helper.rb`). It formats
  integer cents as `NZD 1,250.00`, and negatives as `-NZD 200.00`
  (design-system §7.2).
- **`components/_amount`** (`cents:`, `currency:`). It shows `money(...)` in the
  mono, tabular-figure style from design-system §7.
- **`document_sequences`** table and **`DocumentSequence`** model, from the
  locked `docs/database-schema.md` contract.
- **`Documents::NumberAllocator.call(document_type, year:)`**
  (`app/services/documents/number_allocator.rb`). It returns the next number
  for a type and year and holds a row lock until the caller's transaction
  ends.
- **The `:concurrency` spec tag** from `docs/testing-strategy.md` §4.5
  (`spec/support/concurrency.rb`). The allocator's threaded spec is its first
  user.
- Doc updates for each of the above (see Files / areas).

## Out of scope

- **Proposals and their maths:** proposals, items, tax per line, totals and
  milestone percentage schedules (21b, 21c). No `Rounding` helper beyond
  `half_up`; 21b adds what tax needs.
- **PDFs and Prawn** (21d, OD-05).
- **Using numbers:** issuing anything and calling the allocator from product
  code (feature 22 for proposals, P6 for invoices, receipts and credit notes).
- **Credit display:** the "credit" label beside negative amounts (P6 credit
  notes). The helper only formats the sign.
- **Totals across currencies:** per-currency total rows and aggregate helpers
  (P6, P7).
- **Number formats:** any change to the ADR-014 formats. The ADR allows a
  change before P6; this feature implements them as written.
- **Screen changes:** any new route, controller, Stimulus controller or visible
  change. The organisation form renders exactly as before.
- **Dependencies:** any new gem (ADR-004: no money gem).

## Build loop

The config sets `workflow.stepReview: "feature"` and
`workflow.checkpointCommits: "disabled"`. `/implement` builds the steps in
order and runs each step's checks. It then presents one review packet for the
whole feature. There are no checkpoint commits; `/complete` creates the single
feature commit after review. If a step exposes a gap in the contract, stop and
ask instead of guessing.

## Build steps

- [x] 1. **Currency codes and half-up rounding.**
  - Add `app/models/currency.rb`, a module with:
    - `CODES = %w[ NZD USD ].freeze`;
    - `Currency.default_for(country)`: `"NZD"` when
      `country.to_s.strip.upcase == "NZ"`, otherwise `"USD"`. That includes
      nil and blank, as today. The comment cites A-03.
  - `ClientOrganization`:
    - `default_currency_from_country` sets
      `Currency.default_for(country)` when `default_currency` is blank.
    - The inclusion validation uses `Currency::CODES`.
    - `_form.html.erb` builds its select from `Currency::CODES`.
    - Nothing else changes.
  - Add `app/models/rounding.rb`, a module with `Rounding.half_up(value)`:
    - It returns an Integer. Halves round away from zero (`2.5` to `3`,
      `-2.5` to `-3`), using `value.to_r.round(half: :up)`.
    - It accepts Integer, Rational and BigDecimal.
    - Anything else raises `ArgumentError`, before any arithmetic. That
      includes Float, nil and String. It never converts through `Float`.
  - **Done when** these pass:
    - `spec/models/currency_spec.rb`: `NZ`, `nz`, `" NZ "`, `US`, `AU`, `nil`
      and `""`, and `CODES` is frozen.
    - `spec/models/rounding_spec.rb`:
      - Exact halves and near-halves: `Rational(5, 2)` gives 3,
        `Rational(-5, 2)` gives -3, and `Rational(249_999, 100_000)` gives 2.
      - `BigDecimal("2.5")` gives 3, and `BigDecimal("1.005") * 100` gives
        101, not 100.
      - An Integer passes through unchanged.
      - `2.5`, `nil` and `"2.5"` raise `ArgumentError`.
    - The existing client organisation model, request and system specs, with no
      edits to them.

- [x] 2. **Money helper and amount component.**
  - Add `MoneyHelper#money(cents, currency)` in `app/helpers/money_helper.rb`:
    - It returns a plain String: the currency code, one space, then the amount
      with a comma between thousands and exactly two decimals.
    - A negative amount starts with `-`, before the code.
    - It works from `cents.abs.divmod(100)` and
      `ActiveSupport::NumberHelper.number_to_delimited(units, delimiter: ",")`.
      There is no `Float`, `number_to_currency` or locale lookup.
    - It raises `ArgumentError` unless `cents` is an Integer and `currency` is
      one of `Currency::CODES`. That covers nil, Float, String and a
      lower-case or unknown code. An amount must never show without its code.
  - Add `app/views/components/_amount.html.erb`:
    - Strict locals: `# locals: (cents:, currency:)`.
    - It renders
      `<span class="font-mono tabular-nums whitespace-nowrap"><%= money(cents, currency) %></span>`.
    - `whitespace-nowrap` keeps the code and the number on one line in narrow
      table cells.
    - A one-line ERB comment says what it is for, like the other components.
  - **Done when** these pass:
    - `spec/helpers/money_helper_spec.rb`:
      - `money(125_000, "NZD")` is `"NZD 1,250.00"`.
      - `money(98_000, "USD")` is `"USD 980.00"`.
      - `money(0, "NZD")` is `"NZD 0.00"`.
      - `money(5, "USD")` is `"USD 0.05"`.
      - `money(-20_000, "NZD")` is `"-NZD 200.00"`.
      - `money(123_456_789_012, "NZD")` is `"NZD 1,234,567,890.12"`.
      - `nil`, `1.5`, `"100"`, `"EUR"`, `"nzd"` and a nil currency each raise
        `ArgumentError`.
    - A view spec (`spec/views/components/amount_spec.rb`) renders the
      component. It checks the span's classes and its text `NZD 1,250.00`, and
      that a missing local raises.

- [x] 3. **Document sequences and the number allocator.**
  - Migration `create_document_sequences`:
    - A UUID primary key, like every table.
    - Columns: `document_type` (string, not null), `year` (integer, not null),
      `last_value` (integer, not null, default 0) and timestamps.
    - A unique index on `(document_type, year)`.
    - Check `document_sequences_document_type_check`: `document_type IN
      ('proposal', 'invoice', 'receipt', 'credit_note')`.
    - It runs down and up cleanly.
  - `app/models/document_sequence.rb`:
    `enum :document_type, { proposal: "proposal", invoice: "invoice", receipt:
    "receipt", credit_note: "credit_note" }, validate: true` (ADR-008). No
    other behaviour; numbers come only from the allocator.
  - `Documents::NumberAllocator.call(document_type, year: Time.current.year)`
    (class-method `call`, like `Mfa::SendCode`):
    1. Validate before any SQL. `document_type` (String or Symbol) must be a
       `DocumentSequence` document type. `year` must be an Integer from 1000
       to 9999. Anything else raises `ArgumentError`.
    2. Inside `DocumentSequence.transaction`, which joins the caller's
       transaction:
       - Lock the type and year's row with
         `DocumentSequence.lock.find_by(document_type:, year:)`, which is
         `SELECT ... FOR UPDATE` (ADR-014).
       - Only when it is missing, create it with
         `DocumentSequence.insert({ document_type:, year:, last_value: 0 },
         unique_by: %i[ document_type year ])` (`ON CONFLICT DO NOTHING`), then
         lock it with `find_by!`. (Changed during build: an insert that runs on
         every call makes PostgreSQL serialize issuers at the insert, so the
         lock did no work and the mutation check could not fail.)
       - Add one to `last_value` and save.
    3. Return `format("%s-%d-%04d", prefix, year, last_value)`:
       - The prefixes are `PRO`, `INV`, `RCT` and `CN` (ADR-014). For example,
         `PRO-2026-0001`.
       - Past 9999 the number widens to `PRO-2026-10000`; it never wraps.
  - The default year is the calendar year in the app time zone
    (`config.time_zone`, Pacific/Auckland). Callers may pass the year of their
    issue date.
  - A comment says callers must call the allocator inside their issuing
    transaction. The row lock then lasts until they commit, and a rollback
    returns the number.
  - Add `spec/support/concurrency.rb`, implementing the `:concurrency` tag from
    `docs/testing-strategy.md` §4.5:
    - A tagged example group runs without transactional tests.
    - The group names the tables it touches. They are truncated after each
      example, even when it fails.
    - A tagged group that names no tables fails loudly.
    - The mechanism is up to the build, but it must be reusable by later
      concurrency specs (double issue, conversion, webhooks).
  - **Done when** these pass:
    - `spec/models/document_sequence_spec.rb`:
      - An unknown type is invalid.
      - The database refuses an unknown type, and a duplicate
        `(document_type, year)`, when written with `insert_all` or
        `update_columns`.
    - `spec/services/documents/number_allocator_spec.rb`:
      - The first call for a type and year gives `-0001`, and the next gives
        `-0002`.
      - Each type and each year counts on its own, and each type has its
        prefix.
      - 9999 is followed by `10000`.
      - The default year follows `Time.current` in Pacific/Auckland. Travel to
        `2026-12-31 11:30 UTC`, which is already 2027 in Auckland; the call
        gives `PRO-2027-0001`.
      - Unknown types and bad years raise before any row is written.
      - A call inside a transaction that rolls back (a savepoint) leaves the
        next call with the same number.
    - A `:concurrency` example group in the same file:
      - Two threads, each on its own connection, each allocate a proposal
        number inside a transaction.
      - Thread A allocates and keeps its transaction open until thread B has
        started its call. B gets its number only after A commits.
      - The two numbers are different and consecutive.
      - There are two cases: the year's row already exists, and it does not.
      - The tables are empty afterwards.
    - Proof the lock is tested: with `lock` removed from the allocator, in a
      scratch change that is never committed, the concurrency spec fails.
    - `bin/rails db:rollback` and `bin/rails db:migrate` run cleanly.

- [x] 4. **Review repairs (F-49, F-50, F-51).** All three are in the specs and
  their support; no product code changes.
  - F-49: the race waits for thread A's hand-off with a timeout. If A fails
    before the hand-off, the spec joins A, so A's own exception is reported,
    and the spec fails instead of hanging.
  - F-50: add a third race case. There is no row for the year yet, thread A
    holds its transaction, and two more threads each allocate. The three
    numbers are different and consecutive, and A has `0001`.
  - F-51: the `:concurrency` tag checks its table list in a `before` hook, so a
    misused group fails before its body writes anything. Truncation stays in
    `after`, for valid table lists only.
  - **Done when** these pass:
    - `spec/services/documents/number_allocator_spec.rb`.
    - Three scratch checks, never committed:
      - With the allocator made to raise, the race examples fail within
        seconds and report the raised error.
      - With only the second `lock` removed, the new three-thread case fails.
      - A spec outside the repo tagged `concurrency: true` that writes a row
        fails with the `ArgumentError` before its body runs, and
        `document_sequences` stays empty.

## Files / areas

- **New:**
  - `app/models/currency.rb`, `app/models/rounding.rb`
  - `app/helpers/money_helper.rb`, `app/views/components/_amount.html.erb`
  - `db/migrate/<timestamp>_create_document_sequences.rb` (and `db/schema.rb`)
  - `app/models/document_sequence.rb`,
    `app/services/documents/number_allocator.rb`
  - `spec/support/concurrency.rb`
  - Specs: `spec/models/currency_spec.rb`, `spec/models/rounding_spec.rb`,
    `spec/helpers/money_helper_spec.rb`,
    `spec/views/components/amount_spec.rb`,
    `spec/models/document_sequence_spec.rb`,
    `spec/services/documents/number_allocator_spec.rb`.
- **Changed:** `app/models/client_organization.rb` and
  `app/views/admin/client_organizations/_form.html.erb` (use `Currency` only).
- **Docs:**
  - `docs/database-schema.md` § document_sequences: name the check, and say
    the allocator creates a year's row on first use (`ON CONFLICT DO NOTHING`)
    before locking it.
  - `docs/design-system.md` §7: in the Currency display row, give the
    component's locals (`cents:`, `currency:`), mention `whitespace-nowrap`,
    and set the phase to "P3 (21a)".
  - `docs/testing-strategy.md` §4.5: point to `spec/support/concurrency.rb`
    and show how a group names its tables.
  - `docs/decisions.md` ADR-014: add the default year rule (app time zone) and
    that numbers widen past 9999.

## Data / contracts

- **Currency.**
  - `Currency::CODES == %w[ NZD USD ]` (frozen).
  - `Currency.default_for("NZ") == "NZD"`. Every other value, including nil,
    gives `"USD"`.
- **Rounding.**
  - `Rounding.half_up(Integer | Rational | BigDecimal)` returns an Integer.
    Halves round away from zero.
  - Any other type raises `ArgumentError`.
- **Money.**
  - `money(Integer, "NZD" | "USD")` returns a String:
    `"<CODE> <d,ddd>.<cc>"`, or `"-<CODE> ..."` when negative.
  - Any other input raises `ArgumentError`.
  - The result holds no HTML, so it is also safe in mail text parts and,
    later, PDFs.
- **Amount component.** `render "components/amount", cents:, currency:`
  renders one `span.font-mono.tabular-nums.whitespace-nowrap` holding
  `money(cents, currency)`. It runs no queries.
- **`document_sequences`.**
  - `id` uuid; `document_type` string not null, one of `proposal`, `invoice`,
    `receipt`, `credit_note`; `year` integer not null; `last_value` integer
    not null, default 0; timestamps.
  - Unique `(document_type, year)`.
  - Rows are created and changed only by the allocator. They are never deleted
    outside specs.
- **Number allocator.**
  - `Documents::NumberAllocator.call(document_type, year: Time.current.year)`
    returns a String: `PRO-YYYY-NNNN`, `INV-...`, `RCT-...` or `CN-...`. It is
    zero-padded to four digits and widens after 9999.
  - Bad input raises `ArgumentError` before any SQL.
  - Numbers are sequential per type and year.
  - Inside a caller's transaction, the row stays locked until that transaction
    ends. Concurrent callers therefore wait and get the next number. A
    rollback returns the number, so failed issues leave no gaps.

## Testing

- `bundle exec rspec` for every step's specs as listed. The full suite runs
  once at the end, with `bin/rubocop` and `bin/brakeman --no-pager`.
- No system spec. The feature adds no screen and no JavaScript, and the amount
  component is covered by its view spec (design-system §7: view specs cover
  each partial).
- The concurrency spec uses real transactions and threads, so it must not
  depend on SpecWorld records. A non-transactional example would leave them
  behind.
- Baseline: the full suite passed today (2026-12-12, 1471 examples,
  0 failures) on the product code now on `main` at `c1d4d39`. `AGENTS.md`
  declares no separate Verify command.

## Notes for the AI

- **Floats:** never use one for money. No `to_f`, `Float()` or
  `number_to_currency`. `BigDecimal#to_r` and `Rational` are exact; use them.
- **Fail loudly:** `money` and the allocator raise on bad input, the way
  `status_badge_class` raises `KeyError`. Callers are code, never form params,
  so there is no user-facing error state to design.
- **Keep the existing tests:** the `ClientOrganization` change must leave every
  existing spec passing untouched. If one needs editing, the behaviour changed;
  stop.
- **ADR-014 locking:** keep the documented `SELECT ... FOR UPDATE` path. Don't
  replace it with a single `INSERT ... ON CONFLICT DO UPDATE ... RETURNING`;
  the ADR and schema doc name the lock. The `insert` beforehand only makes sure
  the row exists.
- **Concurrency spec:** it must be deterministic. Use an explicit hand-off
  (a `Queue` or `Concurrent::CyclicBarrier`, plus a short wait so B's statement
  is sent) instead of hoping two threads collide. Join both threads and
  re-raise any exception from them.
- **Don't run the allocator in product code yet.** Feature 22 is its first
  caller.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":17754,"specSha256":"74844e2045c90bdc4654577a3d7009396f1301189b5d5b230098caf89606d3b3","branch":"refs/heads/feature/money-amounts-and-document-numbering","head":"26eff01ee4301a6fee056bd8f1f7f604104625fd","baseRef":"refs/heads/main","baseCommit":"c1d4d39dc54e4925a0e308461c6fa7c54e27d57c","sourceTree":"484f4ad93f5c7206ee788fd07a8245903e82a736","landing":"local-merge","absentOptional":[]} -->

## Findings

### 21a/F-49 [P2] closed - A failure in the race's first thread hangs the concurrency spec instead of failing it

**File:** spec/services/documents/number_allocator_spec.rb:88 (also :83)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: tests)
**Why it matters:** The spec's notes say to join both threads and re-raise any exception from them. That works only after the hand-off. Thread A signals `a_allocated` inside `allocate.tap`, so if `allocate` raises, the signal never comes. The main thread then waits on `a_allocated.pop` with no timeout, and never reaches the joins. A scratch mutation (outside the repo, loaded only into the test process) made the allocator raise. The example sat blocked at line 88 until an external 60-second watchdog stopped it. A real allocator regression would hang `bundle exec rspec` instead of failing it. The CI workflow sets no `timeout-minutes`, so GitHub's 6-hour default would apply. The passing behaviour is correct today.
**Suggested fix:** Wait with a timeout, for example `a_allocated.pop(timeout: 10) or (a.join(1); raise "thread A did not allocate")`. `Thread#join` re-raises thread A's own exception, so the real error is reported. The existing `ensure` still releases and joins both threads. No current requirement is lost.
**Resolution:** Fixed in feature 21a step 4. The race in `spec/services/documents/number_allocator_spec.rb` now waits for thread A's hand-off with `a_allocated.pop(timeout: 10)`. On a timeout it joins A, so A's own exception is reported, and otherwise raises "thread A did not allocate within 10 seconds". A scratch mutation (never committed) made the allocator raise: the three race examples failed with "scratch: allocator failed" after about 10 seconds each, instead of hanging. Awaiting re-review.
Closed 2026-12-12 by /audit independent (fresh subagent, claude-opus-5-5) against 26eff01: re-reviewed `spec/services/documents/number_allocator_spec.rb:76-111`. A scratch probe outside the repo loaded the real spec into a test process with the allocator made to raise. All three race examples failed with that error, about 10 seconds each (31 seconds in all), with no hang. The `ensure` still releases thread A and joins every thread, and `document_sequences` stayed empty. The repair added no new defect.

### 21a/F-50 [P2] closed - No spec fails when the lock after the first-number insert is removed

**File:** app/services/documents/number_allocator.rb:25 (also spec/services/documents/number_allocator_spec.rb:124)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: tests)
**Why it matters:** The allocator needs both locks. The second one, `lock.find_by!` after the insert, keeps numbers unique when three or more issuers ask for a year's first numbers at once. A scratch three-thread probe (outside the repo) showed this. With the committed code it gave `0001`, `0002`, `0003` in 3 of 3 runs. With only that second `lock` removed (a scratch mutation loaded only into the test process) it gave `0002` twice in 3 of 3 runs. Yet all 12 allocator examples still pass with that mutation. The "year's first numbers" example uses two threads, and with two threads the unique-index wait on the insert already serializes them. Removing both locks does fail the "row exists" example, so the spec's "lock is tested" check is met only for the first lock. ADR-014 says numbers are never duplicated. A later refactor could drop the second lock and no test would notice. The code is correct today.
**Suggested fix:** In the `:concurrency` group, add a case with no row yet where thread A holds its transaction and two more threads each allocate. Expect three different, consecutive numbers. Confirm it fails with the second `lock` removed. No current requirement is lost.
**Resolution:** Fixed in feature 21a step 4. A new race case, "gives three issuers different consecutive numbers for the year's first numbers", starts with no row for the year. Thread A holds its transaction while two more threads allocate, and the numbers must be `0001`, `0002` and `0003`. With only the second `lock` removed (a scratch mutation, never committed), it fails with `["PRO-2026-0002", "PRO-2026-0002"]`. Awaiting re-review.
Closed 2026-12-12 by /audit independent (fresh subagent, claude-opus-5-5) against 26eff01: re-reviewed `app/services/documents/number_allocator.rb:19-28` and the new case at `spec/services/documents/number_allocator_spec.rb:141`. A scratch probe outside the repo removed only the second `lock` and loaded the real spec into a test process. The three-issuer case failed in 3 of 3 runs with `["PRO-2026-0002", "PRO-2026-0002"]`, while the two-thread cases still passed, so this case is what guards the second lock. With both locks removed, the row-exists case also fails (`PRO-2026-0008` twice). The committed feature specs passed 5 repeated runs. The repair added no new defect.

### 21a/F-51 [P3] closed - The `:concurrency` tag checks its table list only after the example has run

**File:** spec/support/concurrency.rb:12
**Found:** 2026-12-12 by /audit independent (scope: current; lens: tests)
**Why it matters:** The spec asks that a tagged group naming no tables fails loudly. It does, but the check sits in the `after` hook. By then the example has run outside any test transaction and committed its writes. A scratch spec (outside the repo) tagged `concurrency: true` created one `document_sequences` row. It failed with the intended `ArgumentError`, but the row stayed in the test database (the reviewer removed it). Rows left behind like this survive across runs and can break unrelated specs that expect an empty table. No spec covers the check. The tag is meant to be reused by later concurrency specs, so misuse is likely to happen once.
**Suggested fix:** Move the table-list check into a `before` hook (or check the group's metadata when the context is included), so a misused group fails before its body runs. Keep the truncation in `after`. No current requirement is lost.
**Resolution:** Fixed in feature 21a step 4. `spec/support/concurrency.rb` now checks the table list in a `before` hook, which runs before the group's own hooks and body, and truncates only valid lists in `after`. A scratch spec outside the repo, tagged `concurrency: true` and writing rows in its `before` hook and body, failed with the `ArgumentError`, and `document_sequences` in the test database stayed at 0 rows. Awaiting re-review.
Closed 2026-12-12 by /audit independent (fresh subagent, claude-opus-5-5) against 26eff01: re-reviewed `spec/support/concurrency.rb:9-34`. A scratch spec outside the repo used four bad tags (`true`, `[]`, a Symbol list and a String). Each group wrote rows in its own `before`, its body, and a nested group's `before` and body. All 8 examples failed with the `ArgumentError`, and `document_sequences` stayed at 0 rows. Valid groups still run outside a test transaction and truncate after each example: the full suite passed. The repair added no new defect.

## Independent review

**Status:** passed
**Target commit:** 26eff01ee4301a6fee056bd8f1f7f604104625fd
**Base commit:** c1d4d39dc54e4925a0e308461c6fa7c54e27d57c
**Base ref:** main
**Spec hash:** 74844e2045c90bdc4654577a3d7009396f1301189b5d5b230098caf89606d3b3
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-12-12T00:55:11Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-12T01:02:41Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --short`: pass. HEAD and the merge base match the request, the spec hash matches, the spec is tracked, and only `blueprint/context/review.md` and `blueprint/context/findings.md` differ from the target.
- `bin/rails tailwindcss:build`: pass. The output is byte-identical to the existing ignored build.
- `bin/rails db:test:prepare`: pass. The schema hash was current, so it changed no rows.
- `bundle exec rspec`: pass (1509 examples, 0 failures, system specs included).
- `bin/rubocop`: pass (343 files, no offenses).
- `bundle exec brakeman --no-pager -q`: pass (0 warnings). This is `bin/brakeman` without its `--ensure-latest` network check.
- `bin/rails zeitwerk:check`: pass.
- Feature specs (allocator, sequence, currency, rounding, money helper, amount view) run 5 times: pass (38 examples, 0 failures each time).
- `bundle exec rspec <scratch probe outside the repo>` with the allocator patched only in the test process: raising allocator, second lock removed (3 runs), both locks removed, and four misused `:concurrency` tags. Each failed as expected; see Evidence.
- `bin/rails runner -e test <scratch probe>`: the migration ran down and up inside one rolled-back transaction.
- `psql` row counts for every test table, before and after: unchanged (all data tables at 0 rows, schema version 20261212003116).

## Evidence

- Reviewed the full `c1d4d39..26eff01` delta (24 files): `Currency`, `Rounding`, `MoneyHelper`, `components/_amount`, `DocumentSequence`, `Documents::NumberAllocator`, the migration and schema, the `ClientOrganization` and form changes, `spec/support/concurrency.rb`, six spec files, four docs, the build plan and the overview fingerprint. Also read the unchanged `ClientOrganization` callbacks and normalizers, `SpecWorld`, `rails_helper`, the CI workflow, `config/ci.rb` and ADR-004, ADR-008 and ADR-014.
- Contracts: each in-scope item matches the spec's Data / contracts section. `money` formats with Integer `divmod` and `number_to_delimited`, with no Float, and raises on non-Integer cents and on codes outside `Currency::CODES`. `Rounding.half_up` rejects Float, nil and String before calling `to_r`. The allocator validates the type and year before any SQL.
- `ClientOrganization`: `country` is already normalized with `strip.upcase`, so `Currency.default_for` gives the same defaults as the old `== "NZ"` check. The select and the inclusion list read the same two codes. No other copies of the list or the NZ rule remain in `app/`.
- Locking: in READ COMMITTED, a second creator waits on the unique index during the insert, then finds and locks the committed row. A third waits on the second one's row lock. Locked queries skip the query cache. Probes confirmed the lock-removal failures listed under F-50.
- Migration: down drops the check, the index and the table, and up recreates them with the named check and the unique `(document_type, year)` index. The test database was unchanged afterwards.
- Security: there is no new route, controller, parameter or caller of the allocator. `money` returns plain text that ERB escapes. Brakeman found nothing.
- Performance: the allocator runs 2 statements per number, or 4 for a year's first number. `money` does no I/O. The component runs no queries.
- Tests: no focused, skipped or pending examples. The race fails fast when the allocator raises, and the `:concurrency` tag refuses bad table lists before any write.
- Docs: ADR-014, the schema doc, design-system §7 and testing-strategy §4.5 match the code. The overview `blueprint:source-hash` matches the target plans when recomputed. No em dashes, en dashes or ellipsis characters in the delta.

## Findings

- F-49 [P2] closed (repair re-reviewed and confirmed)
- F-50 [P2] closed (repair re-reviewed and confirmed)
- F-51 [P3] closed (repair re-reviewed and confirmed)
- No new findings. F-19 to F-48 are outside this delta and were left unchanged.

## Remaining risk

- Check was not required and was not run. The feature adds no screen.
- `bin/bundler-audit` and `bin/importmap audit` were not run, because they need the network. The delta changes no Gemfile, lockfile or importmap entry. The `--ensure-latest` network check in `bin/brakeman` was also skipped.
- The race spec relies on a 0.3 second wait for the other threads' statements to reach the database. On a very slow machine a lock regression could pass unnoticed, but correct code cannot fail because of it.
- The allocator holds the sequence row lock until the caller's transaction ends. Feature 22 must keep slow work, such as PDFs and email, outside the issuing transaction.
- `Rounding.half_up` raises `FloatDomainError`, not `ArgumentError`, for a non-finite BigDecimal (`BigDecimal("1") / 0` gives Infinity here). It still fails loudly and has no caller yet. 21b's tax and total maths should keep that in mind.

## Try it now

Run or do:

1. Run `bin/rails db:migrate` if your development database hasn't run this branch's migration yet, then `bin/rails console`.
2. Paste:

   ```ruby
   helper.money(125_000, "NZD")
   numbers = []
   ActiveRecord::Base.transaction do
     numbers = [ Documents::NumberAllocator.call(:proposal), Documents::NumberAllocator.call(:invoice), Documents::NumberAllocator.call(:proposal) ]
     raise ActiveRecord::Rollback
   end
   numbers
   DocumentSequence.count
   ```

Expected:

- `helper.money(125_000, "NZD")` returns `"NZD 1,250.00"`.
- `numbers` is `["PRO-2026-0001", "INV-2026-0001", "PRO-2026-0002"]`. From 1 January, New Zealand time, the year reads 2027.
- `DocumentSequence.count` is `0`. The rollback gave the numbers back, so nothing is left in your development database.

This proves: amounts show their currency code, and document numbers count separately per type and are given back when the issuing transaction rolls back.
