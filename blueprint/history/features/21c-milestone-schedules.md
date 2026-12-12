# Feature: Milestone schedules

**From build-plan:** feature 21c
**Build attempt:** 1
**Status:** verified
**Branch:** feature/milestone-schedules

## Goal

Staff who manage leads can give a draft proposal a payment schedule of
milestones in the builder. A schedule splits the proposal's tax-inclusive Total
one of two ways: by percentage, with the last milestone taking the rounding
remainder, or by fixed amounts. Either way it must add up to exactly the Total
on every save. The builder previews each milestone's amount and the running sum
as staff type, and the proposal's preview page shows the schedule. The server
works out and checks every amount itself. Hourly proposals have no schedule.

## In scope

- `proposal_milestones` table and `ProposalMilestone` model (title, optional
  description, optional due date, percentage or fixed amount, amount).
- A schedule-wide "Split by" choice: Percentage or Fixed amount. One kind per
  schedule, never mixed (product owner, 2026-12-13).
- Percentage schedules: amounts split the proposal's `total_cents` (including
  tax), each rounded half up, with the last milestone taking the remainder.
  The percentages must add up to exactly 100% on every save.
- Fixed-amount schedules: the amounts must add up to exactly `total_cents` on
  every save.
- The Milestones card in the builder appears for fixed price and milestone
  billing. Saving as Hourly while milestones remain is refused (product owner,
  2026-12-13).
- A `milestones` Stimulus controller that adds and removes milestones, switches
  the inputs with Split by, shows or hides the card with the billing model, and
  previews amounts and the running sum. Money maths shared with `line-items`
  move to one module.
- A Milestones section on the proposal preview page.
- Error summary entries for milestones ("Milestone N: ...") and for the
  schedule as a whole.
- Docs: ADR-031 for the schedule rules, plus the `proposal_milestones` notes in
  the schema doc and the `milestones` controller in the design system.

## Out of scope

- Mixed schedules (some milestones by percentage, some by fixed amount).
- Preset schedules such as a 30/40/30 button, and reordering by drag. Staff
  type each milestone, and rows keep form order.
- Whether milestone billing needs a schedule before a proposal can be issued,
  and every issue rule (22).
- Milestones in the PDF (21d) and the proposal snapshot (22).
- Project milestones, copying a schedule into a project at conversion
  (Phase 4), and milestone invoices (35).
- Adding milestones without JavaScript. The Add milestone button needs
  JavaScript, as Add line does. A form without JavaScript still saves the
  milestones it already shows.
- F-49 (a stale form posting a line id that an earlier save removed). Milestone
  ids behave the same way and stay under that open finding.

## Build loop

`workflow.stepReview` is `feature` and `workflow.checkpointCommits` is
`disabled`. Build every step, with each step's focused specs passing before its
box is checked. Run the full gate once at the end, then present one review
packet. `/complete` makes the feature commit.

Configured gates (`qualityGates.regular`): Audit and Check are `manual`.
Independent review is `when-sensitive`, and this work adds a migration and
money rules on shared persisted data, so it is selected. Try guide is
`when-testable`, and a safe builder path exists.

## Build steps

- [x] **1. Milestone data and schedule rules.**
  - Migration `create_proposal_milestones`, with the columns, checks and index
    in Data / contracts.
  - `ProposalMilestone` model.
  - On `Proposal`: `has_many :proposal_milestones` with nested attributes, the
    `milestone_split` virtual attribute, `kept_milestones`, and schedule
    calculation after the totals in the existing `before_validation`.
  - Schedule validations: percentage sum, amount sum, negative remainder,
    Hourly with milestones, and an invalid split.
  - `Proposal.format_basis_points`, shared by `tax_rate_percent`, the milestone
    percentage and the sum error.
  - A `milestones` transient in the proposal factory and a
    `proposal_milestone` factory.
  - ADR-031 and the schema doc notes.
  - **Done when:**
    - `spec/models/proposal_milestone_spec.rb` and the new examples in
      `spec/models/proposal_spec.rb` pass.
    - Every worked example in Data / contracts is covered.
    - Every error message is covered, and each named check constraint is
      covered through `update_columns`.
    - Line edits recompute a percentage schedule's amounts.
    - Switching a saved schedule from Percentage to Fixed amount clears its
      percentages.
    - A total too small to split fails validation, not the database check.

- [x] **2. Milestones in the builder form (server side).**
  - Permit `milestone_split` and `proposal_milestones_attributes` in
    `Admin::ProposalForm::ATTRIBUTES`.
  - A Milestones card after Totals, holding:
    - the Split by select;
    - the rows (`_milestone_fields` partial);
    - a `<template>` for new rows;
    - a hidden Add milestone button;
    - the Hourly note and the running-sum line.
  - The card is rendered `hidden` unless its visibility rule holds.
  - Each row's inactive input (percentage or amount) is rendered `hidden`
    according to the current split.
  - `proposal_error_items` gains milestone and schedule entries.
  - Locale labels.
  - **Done when** request specs (`spec/requests/admin/proposals_spec.rb` for
    edit and update, `spec/requests/admin/leads/proposals_spec.rb` for create)
    show:
    - a schedule saved by percentage and by fixed amount, with stored amounts
      matching the rules;
    - a milestone removed through `_destroy`;
    - posted `amount_cents`, `percentage_bps` and `position` having no effect;
    - another proposal's milestone id answering 404;
    - each schedule error answering 422 with its summary entry and link;
    - "Milestone 1: Title can't be blank" linked to the row's title field;
    - Hourly with milestones refused with the billing-model error, and Hourly
      after removing every milestone saving;
    - the card hidden for a new form with no billing model and shown for a
      fixed price draft.

- [x] **3. Milestones on the preview page.**
  - `Admin::ProposalsController#show` preloads `proposal_milestones`.
  - `show.html.erb` renders a Milestones section after the Totals card when its
    visibility rule holds: a table, or an empty state.
  - **Done when** request specs show:
    - the table with titles, descriptions, due dates or "Not set", percentages
      (percentage schedules only) and amounts with their currency code;
    - the empty state for a fixed price draft with no milestones;
    - no section for an Hourly draft;
    - `<script>` text in a milestone title and description rendered escaped;
    - a query-count example proving that more milestones add no queries.

- [x] **4. The `milestones` controller and shared money maths.**
  - Move `hundredths`, `halfUp`, `money`, `percentage` and the shared formats
    and ceilings from `line_items_controller.js` into
    `app/javascript/lib/money.js`.
  - Pin that module with `pin_all_from "app/javascript/lib", under: "lib"`, and
    import it in both controllers.
  - `line-items` dispatches `line-items:totals` with the previewed total and
    currency after every refresh.
  - The new `milestones_controller.js` sits on the same form element and does
    the following:
    - adds and removes rows, with focus moving as for lines;
    - renumbers the "Milestone N" legends;
    - swaps each row's percentage and amount inputs when Split by changes;
    - shows or hides the card and the Hourly note when the billing model
      changes;
    - previews each row's amount and the running sum, using the server's rules.
  - Add the design-system row for `milestones`.
  - **Done when** `spec/system/proposal_builder_spec.rb` gains a milestones
    example, the existing example still passes, and both run axe through
    `expect_wcag_clean`. The new example covers:
    - the card appearing when Fixed price is chosen;
    - adding three milestones;
    - 30/40/30 of NZD 345.09 previewing `NZD 103.53`, `NZD 138.04` and
      `NZD 103.52`;
    - a running sum of "Percentages add up to 70% (100% needed)." before the
      last row;
    - removing a row moving focus;
    - switching to Fixed amount showing the amount inputs and the amounts sum;
    - choosing Hourly with rows showing the Hourly note;
    - saving and seeing the schedule on the preview page;
    - reopening the edit page previewing the saved amounts on load.

- [x] **5. Repair independent-review findings F-52 (P1) and F-53 (P3).**
  - **F-52:** make the totals handshake work whichever controller connects
    first. `milestones` dispatches `milestones:connected` at the end of
    `connect()`, and the form adds `milestones:connected->line-items#refresh`
    to its `data-action`. Whichever controller connects second then sends or
    receives a `line-items:totals` event.
  - **F-53:** add the two missing schedule-error request examples to the update
    block of `spec/requests/admin/proposals_spec.rb`, each answering 422 with
    its summary entry linked to `#proposal_milestone_split`:
    - the too-small total (3 cents split as 16.67% four times and 16.66%
      twice);
    - `milestone_split: "barter"`.
  - **Done when:**
    - a new system example opens a saved percentage schedule's edit page and a
      saved fixed schedule's edit page with `visit` (a full page load, not a
      Turbo visit), and sees the saved amount previews and the running sum
      with both figures;
    - the existing Turbo-visit check still passes;
    - the two request examples pass;
    - F-52 and F-53 are marked `fixed` in the ledger.

## Files / areas

- New:
  - `db/migrate/<timestamp>_create_proposal_milestones.rb`
  - `app/models/proposal_milestone.rb`
  - `app/views/admin/proposals/_milestone_fields.html.erb`
  - `app/javascript/controllers/milestones_controller.js`
  - `app/javascript/lib/money.js`
  - `spec/factories/proposal_milestones.rb`
  - `spec/models/proposal_milestone_spec.rb`
- Changed:
  - `app/models/proposal.rb`
  - `app/controllers/concerns/admin/proposal_form.rb`
  - `app/controllers/admin/proposals_controller.rb` (show preload)
  - `app/views/admin/proposals/_form.html.erb`
  - `app/views/admin/proposals/show.html.erb`
  - `app/helpers/proposals_helper.rb`
  - `app/javascript/controllers/line_items_controller.js`
  - `config/importmap.rb`
  - `config/locales/en.yml`
  - `db/schema.rb`
  - `spec/factories/proposals.rb`
  - `spec/models/proposal_spec.rb`
  - `spec/requests/admin/proposals_spec.rb`
  - `spec/requests/admin/leads/proposals_spec.rb`
  - `spec/system/proposal_builder_spec.rb`
- Docs:
  - `docs/decisions.md` (ADR-031)
  - `docs/database-schema.md` (`proposal_milestones`)
  - `docs/design-system.md` (Stimulus table)

## Data / contracts

### `proposal_milestones`

| Column | Type | Rules |
|---|---|---|
| id | uuid | primary key |
| proposal_id | uuid, not null | FK, `ON DELETE CASCADE`; covered by the composite index |
| position | integer, not null | 1..n in form order, renumbered on every save |
| title | string, not null | 1 to 150 characters, NUL removed, stripped |
| description | text | up to 2,000 characters, NUL removed, stripped, blank becomes NULL |
| due_on | date | optional; years 1 to 9999 |
| percentage_bps | integer | NULL for a fixed-amount milestone; check `percentage_bps BETWEEN 1 AND 10000` (`proposal_milestones_percentage_bps_check`) |
| amount_cents | bigint, not null | check `amount_cents >= 0` (`proposal_milestones_amount_cents_check`) |
| created_at, updated_at | timestamptz | |

The index on `(proposal_id, position)` is not unique, the same as
`proposal_items`. `ProposalMilestone` has
`belongs_to :proposal, inverse_of: :proposal_milestones, touch: true`.
`Proposal` has
`has_many :proposal_milestones, -> { order(:position) }, inverse_of: :proposal`
and `accepts_nested_attributes_for :proposal_milestones, allow_destroy: true, reject_if: :all_blank`.
A milestone id resolves only among the proposal's own milestones, so another
proposal's id raises `RecordNotFound` (404).

### Split by (`Proposal#milestone_split`)

- A virtual attribute, never stored: `"percentage"` or `"amount"`.
- It reads the submitted value when there is one. Otherwise a schedule whose
  kept milestones have no percentage reads `"amount"`, and anything else
  `"percentage"` (the default, including no milestones).
- Any other submitted value is refused: "Split by must be Percentage or Fixed
  amount".
- The form shows it as a select labelled "Split by", with options Percentage
  and Fixed amount.

### Schedule calculation

The calculation runs in `before_validation`, after the totals, on the kept
milestones (not marked for destruction), in form order.

- **Base:** `total_cents`, including tax (ADR-031).
- **Percentage mode:**
  - Each milestone's percentage text is parsed with
    `Proposal.parse_basis_points`. It accepts up to 3 digits and 2 decimals,
    for example `30`, `33.33` or `100`.
  - A valid percentage is 1 to 10000 basis points. Blank, unparseable and 0 are
    invalid.
  - When every percentage is valid and they sum to 10000: every milestone but
    the last gets `Rounding.half_up(Rational(total_cents * bps, 10_000))`, and
    the last gets `total_cents` minus the others' sum.
  - When every percentage is valid but the sum is not 10000: each milestone
    gets its own half-up share (no remainder rule), and the save fails with the
    sum error.
  - A milestone with an invalid percentage has a nil amount and fails
    validation.
- **Amount mode:**
  - `percentage_bps` is set to nil.
  - `amount_cents` is the typed amount parsed with `ProposalItem.parse_cents`,
    for example `1,250.00` or `100`.
  - Valid amounts are greater than 0 and at most `Proposal::MAX_AMOUNT_CENTS`.
- No Float anywhere: Integer and Rational maths only.

### Worked examples

These are required spec examples.

| Total (cents) | Schedule | Amounts (cents) |
|---|---|---|
| 34509: 3 lines of 100.03, GST 15% per line | 30 / 40 / 30 % | 10353, 13804, 10352 |
| 10001 | 30 / 40 / 30 % | 3000, 4000, 3001 |
| 10001 | 50 / 50 % | 5001, 5000 |
| 100 | 33.33 / 33.33 / 33.34 % | 33, 33, 34 |
| 0: no lines | 100 % | 0 |
| 3 | 16.67 ×4, 16.66 ×2 % | refused: the remainder would be −1 |
| 34509 | fixed 100.00 + 245.09 | 10000, 24509 (saves) |
| 34509 | fixed 100.00 + 245.00 | refused: sums to 34500 |

### Validation messages

The sum and remainder checks run only when every kept milestone's own value is
valid and the billing model is not Hourly.

| Attribute | Full message |
|---|---|
| `milestone_percentages` | "Milestone percentages must add up to 100%. They add up to 70%." (the sum uses `Proposal.format_basis_points`, for example `99.99%` or `120%`) |
| `milestone_percentages` | "Milestone percentages can't split a total this small. Use fewer milestones." (when the last amount would be negative) |
| `milestone_amounts` | "Milestone amounts must add up to the proposal total." (the form's running sum shows the figures) |
| `billing_model` | "Billing model can't be Hourly while there are milestones. Remove them, or choose another billing model." |
| `milestone_split` | "Split by must be Percentage or Fixed amount" |

Milestone rows:
- Title: can't be blank; at most 150 characters.
- Description: at most 2,000 characters.
- Due date: "must be a real date" outside years 1 to 9999.
- In percentage mode, Percentage (%): "can't be blank", or "must be a percentage
  from 0.01 to 100, with at most 2 decimal places".
- In amount mode, Amount: "can't be blank", "must be an amount like 1250.00",
  "must be greater than 0", or "is too large".

### Error summary

- `proposal_error_items` lists each milestone error as "Milestone N: <full
  message>". N counts the visible rows, the same as lines.
- Each entry links to `#proposal_proposal_milestones_attributes_<index>_<field>`.
  `percentage_bps` maps to `percentage` and `amount_cents` to `amount`.
- `milestone_percentages`, `milestone_amounts` and `milestone_split` link to
  `#proposal_milestone_split`.
- `billing_model` already links to its field.

### Visibility

- **Builder card:** shown when the billing model is `fixed_price` or
  `milestone`, or the form has kept milestones. Otherwise it is rendered with
  `hidden`. The controller applies the same rule live.
- **Hourly note:** while the billing model is Hourly and rows remain, the card
  stays visible with "Hourly proposals can't have milestones. Remove them, or
  choose another billing model."
- **Preview page:** shows the Milestones section when the billing model is
  `fixed_price` or `milestone`, or the proposal has milestones.

### Form and preview contracts

- Strong params add `:milestone_split` and
  `{ proposal_milestones_attributes: [ [ :id, :title, :description, :due_on, :percentage, :amount, :_destroy ] ] }`.
  Never permit `position`, `percentage_bps` or `amount_cents`.
- Row fields:
  - Title (text, maxlength 150).
  - Due date (date, min `0001-01-01`, max `9999-12-31`).
  - Percentage (%) (text, `inputmode="decimal"`).
  - Amount (text, `inputmode="decimal"`).
  - An amount preview, shown in percentage mode only.
  - Description (textarea, maxlength 2,000).
  - A hidden `_destroy` field and a hidden Remove milestone button.
  - Readers return the typed text, or the stored value formatted as `30` /
    `33.33` and `1250.00`.
- Running-sum line, rendered by the server from the in-memory proposal and
  updated live:
  - Percentage mode: "Percentages add up to 70% (100% needed)." or
    "Percentages add up to 100%."
  - Amount mode: "Amounts add up to NZD 300.00. The total is NZD 345.09."
  - "—" for amounts when the currency is not NZD or USD, the same as the
    totals card.
- Preview table, captioned "Milestones":
  - Columns: Milestone (title, with the description below it as escaped
    `whitespace-pre-line` text), Due date (a `<time>` element in `:long`
    format, or "Not set"), Percentage (percentage schedules only, for example
    `30%`), and Amount (the `components/amount` partial).
  - Empty state: "No milestones yet", "Add a payment schedule when you edit
    this draft."
- `line-items:totals` event detail is `{ total: BigInt | null, currency: string }`.
  `total` is null when the tax rate is invalid, and the milestone amounts then
  show "—".

## Testing

- **Baseline:** observed in this session during the 21b `/complete`, on a code
  tree identical to `main` at `63cd034`:
  - `bundle exec rspec`: 1668 examples, 0 failures;
  - `bin/rubocop`: 361 files, no offenses;
  - `bin/brakeman --no-pager`: 0 warnings.
- **Model specs:**
  - every worked example and validation message;
  - check constraints through `update_columns` inside `requires_new`
    transactions (the 21b pattern);
  - recompute on line edits;
  - switching the split;
  - renumbering positions;
  - `touch` on a milestone-only change;
  - hourly with milestones marked for destruction saving.
- **Request specs:** as listed in steps 2 and 3, using the existing helpers and
  the 21b request spec patterns.
- **System spec:** one new example in `spec/system/proposal_builder_spec.rb`,
  with `expect_wcag_clean` on the card in both modes. The existing `totals`
  helper reads `main dl div`, so milestone markup must not use `<dl>` inside
  the form.
- **Final gate:** `bundle exec rspec`, `bin/rubocop` and
  `bin/brakeman --no-pager`.

## Notes for the AI

- Follow the 21b patterns exactly:
  - strict locals in partials;
  - `TechDriveFormBuilder` fields with locale labels;
  - buttons rendered `hidden` and revealed in `connect()`;
  - a `<template>` cloned with an index placeholder (`NEW_MILESTONE`);
  - removed saved rows kept hidden with `_destroy=1` after a failed save;
  - `update_draft`'s row lock covering milestones in the same save.
- Reuse what exists:
  - `Proposal.parse_basis_points` (milestones also refuse 0);
  - `ProposalItem.parse_cents`;
  - `Rounding.half_up`;
  - `Proposal::MAX_AMOUNT_CENTS`;
  - the amount component;
  - `money` in views.
  Do not format money in the model. Extract `Proposal.format_basis_points` from
  `tax_rate_percent` rather than copying it.
- User text renders through ERB escaping only, with no `html_safe` or `raw`.
  The controller writes only `textContent` and the `hidden` property, and the
  template holds no user data.
- Both controllers sit on the form element. Put `milestones` before
  `line-items` in `data-controller`, so that it is connected before the first
  `line-items:totals` event. The edit-page check in step 4 proves the order. If
  it fails, re-dispatch after connect rather than reading line-items' DOM.
- JavaScript maths stay in BigInt, mirroring the server. Percentage text uses
  the same pattern as the tax rate, accepting 1 to 10000 basis points. The
  last-row remainder applies only when the percentages sum to exactly 10000.
- Keep the remainder on the last kept milestone in form order, not the last
  saved position.
- Do not add a database constraint for "one kind per schedule" or "sums to the
  total". They are model rules (ADR-031), and the sums depend on the parent's
  total.
- Use the `select` from `TechDriveFormBuilder` for Split by. No radio-group
  helper exists, and none is needed.
- Update the `Proposal` and form header comments, which currently say
  "every PRD §7 field but milestones (21c)".

## Evidence

All observed on `feature/milestone-schedules` on 2026-12-13.

- **Step 1:**
  - `spec/models/proposal_spec.rb`, `spec/models/proposal_milestone_spec.rb`
    and `spec/models/proposal_item_spec.rb`: 73 examples, 0 failures.
  - Every worked example, every validation message and the two new check
    constraints are covered.
- **Steps 2 and 3:**
  - `spec/requests/admin/proposals_spec.rb` and
    `spec/requests/admin/leads/proposals_spec.rb`: 63 + 26 examples, 0
    failures.
  - `spec/requests/admin/client_organization_proposals_spec.rb` and
    `spec/helpers`: 96 examples, 0 failures.
- **Step 4:**
  - `spec/system/proposal_builder_spec.rb`: 3 examples, 0 failures, with
    `expect_wcag_clean` in both split modes.
  - Reopening the edit page previews the saved amounts, so the controller
    order on the form works.
- **Independent review** of checkpoint `b7f05f5`: `changes-requested`, with
  F-52 (P1, a full page load connects line-items first and the milestone
  previews show "—") and F-53 (P3, two schedule errors without a request
  example).
- **Step 5:**
  - The new full-page-load system example failed before the repair
    (previews `—`, `—`) and passed after it, 3 runs of 3.
  - `spec/system/proposal_builder_spec.rb`: 4 examples, 0 failures.
  - `spec/requests/admin/proposals_spec.rb`: 67 examples, 0 failures.
  - F-52 and F-53 are marked `fixed`.
- **Final gate after step 5:**
  - `bundle exec rspec`: 1733 examples, 0 failures.
  - `bin/rubocop`: 365 files, no offenses.
  - `bin/brakeman --no-pager`: 0 errors, 0 security warnings.
- **Not run:**
  - `bin/bundler-audit` and `bin/importmap audit`, which are network-backed.
    The change adds no gem and no package pin; the only importmap change is
    `pin_all_from "app/javascript/lib"`.
  - No dev server was started.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":23338,"specSha256":"70182348c5f9cc3a294155c189ee834c717cc53af27309456e99cc7f6289bda3","branch":"refs/heads/feature/milestone-schedules","head":"fe0fc0278d21336a1696761918d6a246e9ab7afd","baseRef":"refs/heads/main","baseCommit":"63cd034179e906c5d259ca5768bf79c69b5b9a2d","sourceTree":"4fa235e9bae19e4e62dc3bca2f941eec928f517a","landing":"local-merge","absentOptional":[]} -->

## Findings

### 21c/F-52 [P1] closed - After a full page load the builder previews no milestone amounts, because line-items connects first and its totals event is lost

**File:** app/javascript/controllers/milestones_controller.js:24 (also app/views/admin/proposals/_form.html.erb:10, app/javascript/controllers/line_items_controller.js:83, spec/system/proposal_builder_spec.rb:155)
**Found:** 2026-12-13 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** The milestones controller learns the previewed total only from the `line-items:totals` event. Line-items sends that event from `refresh()`, which its own `connect()` calls. The spec relies on `data-controller="milestones line-items"` to connect milestones first, and says to re-dispatch after connect if that order fails. That order holds only for Turbo visits, where both controllers are already registered.

On a full page load, `eagerLoadControllersFrom` registers each controller when its dynamic `import()` resolves, in importmap key order (`line_items_controller` before `milestones_controller`). So line-items connects and dispatches before milestones is listening. Milestones then connects with `total = null`, and its first `refresh()` replaces the server-rendered previews with `NOT_SHOWN`.

A scratch system spec (outside the repo, then deleted) confirmed it:
- It opened the edit page of a saved 50/50 schedule with `visit`, three times. Each time, `window.Stimulus` showed the form's controllers connected as `line-items,milestones`.
- Both previews showed `NOT_SHOWN` instead of NZD 50.01 and NZD 50.00.
- A saved fixed schedule's running sum showed `NOT_SHOWN` for both its sum and its total.

Typing in a milestone does not recover the previews. Only a line-items refresh does (editing a line, the currency or the tax fields). So reloading the edit page, opening it in a new tab, or the first visit after a deploy shows a schedule with no amounts. In Fixed amount mode it also hides the figures that the "Milestone amounts must add up to the proposal total." error relies on.

Step 4's done-when ("reopening the edit page previewing the saved amounts on load") is met only through `click_link "Edit"`, a Turbo visit, so no spec covers the failing path. Saved amounts are unaffected, because the server works them out on save.
**Suggested fix:** Apply the spec's own fallback: make the handshake work in either order. For example, have milestones dispatch `milestones:connected` at the end of `connect()`, and add `milestones:connected->line-items#refresh` to the form's `data-action`. Then whichever controller connects second triggers a totals event that milestones receives. Add a system example that opens a saved schedule's edit page with `visit` (a full page load). It should expect the saved amounts in the previews and, for a fixed schedule, both figures in the running sum. No current requirement is lost.
**Resolution:** Fixed in feature 21c step 5. `milestones` now dispatches `milestones:connected` at the end of `connect()`, and the form routes it to `line-items#refresh` (`app/javascript/controllers/milestones_controller.js`, `app/views/admin/proposals/_form.html.erb`). Whichever controller connects second, a `line-items:totals` event reaches milestones. The new system example "previews a saved schedule after a full page load, whichever controller connects first (F-52)" opens a saved percentage schedule and a saved fixed schedule with `visit`. It failed before the repair (previews `—`, `—`) and passes after it, 3 runs of 3. The Turbo-visit check still passes. Awaiting re-review.

Closed by the 2026-12-13 independent review of checkpoint `fe0fc02` (fresh subagent, all four lenses over `63cd034..fe0fc02`). The handshake in `app/javascript/controllers/milestones_controller.js:29-37` and `app/views/admin/proposals/_form.html.erb:9-11` was re-read. A scratch system spec (outside the repo, then deleted) did two things:
- It opened a saved 50/50 schedule's edit page with `visit` three times. Each time it previewed NZD 50.01 and NZD 50.00.
- It then forced each connect order by resetting the form's `data-controller` and logged the events. With `line-items milestones` the sequence was `line-items:totals` (not yet heard), `milestones:connected`, then `line-items:totals`. With `milestones line-items` it was `milestones:connected` (not yet heard), then `line-items:totals`. Both orders previewed NZD 50.01 and NZD 50.00.

An invalid tax rate still shows `—` in both previews, as the spec says. The repair only adds one extra `line-items#refresh` when milestones connects, which changes nothing. No new defect was found. The committed example waits for both Add buttons, which `connect()` reveals before the handshake runs, so it fails if the handshake breaks. `spec/system/proposal_builder_spec.rb` passed 3 runs of 3 (4 examples each).

### 21c/F-53 [P3] closed - No request example covers two of the five schedule errors: the too-small total and an unknown Split by

**File:** spec/requests/admin/proposals_spec.rb:290 (also spec/requests/admin/leads/proposals_spec.rb:101)
**Found:** 2026-12-13 by /audit independent (scope: current; lens: tests)
**Why it matters:** Step 2's done-when asks for "each schedule error answering 422 with its summary entry and link". The request specs cover the percentage sum, the amounts sum, and Hourly with milestones. Two errors are covered only in the model spec: "Milestone percentages can't split a total this small. Use fewer milestones." and "Split by must be Percentage or Fixed amount". So no example checks their 422 response or their `#proposal_milestone_split` link. A scratch request spec (outside the repo, then deleted) confirmed that both answer 422, with the summary entry linked to `#proposal_milestone_split`. The behaviour is correct today. What's missing is the regression guard the spec names.
**Suggested fix:** Add two examples to the update block of `spec/requests/admin/proposals_spec.rb`, each expecting 422 and the summary entry linked to `#proposal_milestone_split`:
- a 3-cent total split as 16.67% four times and 16.66% twice;
- `milestone_split: "barter"`.

No current requirement is lost.
**Resolution:** Fixed in feature 21c step 5. Two request examples in `spec/requests/admin/proposals_spec.rb` cover the too-small total (3 cents split as 16.67% four times and 16.66% twice) and `milestone_split: "barter"`. Each answers 422 with its summary entry linked to `#proposal_milestone_split`. Awaiting re-review.

Closed by the 2026-12-13 independent review of checkpoint `fe0fc02`. Both examples are in the update block of `spec/requests/admin/proposals_spec.rb`: "refuses a total too small to split, linking the error to Split by (F-53)" and "refuses an unknown way of splitting, linking the error to Split by (F-53)". Each asserts 422, the exact summary text linked to `#proposal_milestone_split`, and that no milestone was stored. The unknown-split example also asserts `aria-invalid` on the field. `bundle exec rspec spec/requests/admin/proposals_spec.rb -e "F-53"` passed 4 examples (admin and staff_leads), with 0 failures. All five schedule errors now have a request example.

## Independent review

**Status:** passed
**Target commit:** fe0fc0278d21336a1696761918d6a246e9ab7afd
**Base commit:** 63cd034179e906c5d259ca5768bf79c69b5b9a2d
**Base ref:** origin/main
**Spec hash:** 70182348c5f9cc3a294155c189ee834c717cc53af27309456e99cc7f6289bda3
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-12-12T12:01:04Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-12T12:10:55Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `bundle exec rspec`: pass (1733 examples, 0 failures, system specs included)
- `bin/rubocop`: pass (365 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 errors, 0 security warnings)
- `bundle exec rspec spec/system/proposal_builder_spec.rb`, 3 runs: pass (4 examples, 0 failures each run)
- `bundle exec rspec spec/requests/admin/proposals_spec.rb -e "F-53"`: pass (4 examples, 0 failures)
- Scratch system spec outside the repo (deleted afterwards), forcing each controller connect order: pass
- `bin/bundler-audit`: unavailable (network-backed; not run without approval)
- `bin/importmap audit`: unavailable (network-backed; not run without approval)
- `bin/ci`: unavailable (runs setup and the two network-backed audits)

## Evidence

- Freshness: `HEAD` is `fe0fc02`, and `git merge-base origin/main HEAD` is `63cd034`. `origin/HEAD` points to `origin/main`. The tracked spec's SHA-256 matches, and only `blueprint/context/review.md` and `blueprint/context/findings.md` differ from the target.
- Reviewed all 26 changed paths in `63cd034..fe0fc02` against the spec:
  - the migration and schema;
  - `Proposal` and `ProposalMilestone`;
  - `Admin::ProposalForm`, `Admin::ProposalsController#show` and both create controllers;
  - `ProposalsHelper`, `_form`, `_milestone_fields` and `show`;
  - `lib/money.js`, `milestones_controller.js` and `line_items_controller.js`;
  - importmap, locale, docs, factories, and the model, request and system specs.
- Data integrity:
  - The model works out every amount. Strong params never permit `position`, `percentage_bps` or `amount_cents`, and a request example shows posted values are ignored.
  - Milestone ids resolve only among the proposal's own milestones (404).
  - The two check constraints and the cascade foreign key are in place. Every worked example in the spec matches the code's Integer and Rational maths.
- Security:
  - User text renders only through ERB and `tag` escaping, and the controller writes only `textContent` and `hidden`.
  - The template holds no user data. Authorization and policy scopes are unchanged.
- Performance: `show` preloads `proposal_milestones`, and a query-count request example covers it. The edit page loads the association once. Validation work is linear in the number of rows.
- F-52 re-review: a scratch probe forced both connect orders and logged the events. Each order delivered a `line-items:totals` event after milestones connected, and both previewed NZD 50.01 and NZD 50.00. The committed full-page-load example waits for both controllers before it reads the previews.
- The Tailwind build (git-ignored) already contains the new milestone classes. The repair checkpoint added none, so the axe runs used current CSS.

## Findings

- F-52 [P1] closed: re-reviewed, and the handshake works in both connect orders
- F-53 [P3] closed: both request examples are present and pass
- F-49 [P3] open: unchanged and out of scope per the spec; milestone ids share its path
- No new findings

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run (network-backed), so no current dependency vulnerability scan backs this receipt. The delta adds no gem and no external pin; the only importmap change is `pin_all_from "app/javascript/lib"`.
- `bin/ci` was not run, because it includes those network-backed audits. Its local parts (RuboCop, Brakeman and RSpec) were run on their own.
- No dev server was started and `/check` was not run, because Check was not required. Browser evidence comes from the RSpec system specs and the scratch probe only.
- Without JavaScript, a refused too-small schedule shows the last milestone's in-memory preview as `-NZD 0.01`, where the controller shows `—`. This is cosmetic, only visible before JavaScript connects, and not recorded as a finding.

## Try it now

Run or do:

1. Run `bin/rails db:migrate` if your development database hasn't run this feature's migration yet. Start the app yourself with `bin/dev`, then sign in at http://localhost:3000/login with your administrator account.
2. Open **Leads**, open a New Zealand lead, and select **Draft proposal**.
3. Enter a title and choose **Fixed price**. Fill the first line with Description `Design`, Quantity `1`, Unit amount `100.03`. Select **Add line** twice and fill both new lines the same way. Set Tax rate (%) to `15` and Tax label to `GST`.
4. In **Milestones**, select **Add milestone** three times and fill Title and Percentage (%): `Deposit` `30`, `Build` `40`, `Launch` `30`.
5. Select **Save draft**, then select **Edit** and reload the page in your browser.

Expected:

- Before you save, the milestone amounts read `NZD 103.53`, `NZD 138.04` and `NZD 103.52`, and the line under them says "Percentages add up to 100%."
- After you save, the preview page's Milestones table lists 30%, 40% and 30% with the same amounts, which add up to the Total of `NZD 345.09`.
- After the reload on the edit page, the same three amounts still show, not "—".

This proves the schedule splits the tax-inclusive total and the last milestone takes the rounding remainder: its own 30% share would be 103.53, but it gets 103.52. The reload check proves the F-52 repair.

A lead outside New Zealand shows USD instead. If you have no lead, submit an enquiry at `/contact` first.
