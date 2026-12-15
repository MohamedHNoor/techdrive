# Feature: Proposal review link

**From build-plan:** feature 22b
**Build attempt:** 1
**Status:** verified
**Branch:** feature/proposal-review-link

## Goal

The recipient of an issued proposal gets a signed, expiring link in the issued
email. The link opens `/proposal_reviews/:token`, a read-only page rendered from
the stored snapshot, with no sign-in. The first view moves the proposal from
`sent` to `viewed`, records when that happened, and writes the
`proposal.viewed` audit entry. Staff see the Viewed status and the first-view
time on the admin proposal page. This implements OD-06 steps 2 and 3
(`docs/decisions.md`) and the review-link part of P3-13.

## In scope

- A `viewed` status on `Proposal`, a `first_viewed_at` column and a database
  check that a viewed proposal has a first-view time.
- The review token: `generates_token_for :review`, valid for 30 days or until
  the proposal's expiry date, whichever is sooner, and only while the proposal
  is `sent` or `viewed`.
- `GET /proposal_reviews/:token`, which needs no sign-in, uses the auth layout
  with a wider card, is marked noindex and renders every snapshot section.
- One "unavailable" response (404) for every bad, expired or closed link. It
  never says which check failed.
- Recording the first view under the proposal's row lock, exactly once, with a
  `proposal.viewed` audit entry that carries IP address, user agent and request
  id.
- The review link in both parts of `ProposalMailer.issued`, with a sentence on
  how long it works.
- The review token kept out of the "Started GET" log line, as invitation and
  reset tokens already are.
- A `viewed` status badge mapping. Every admin list and page that shows a
  proposal status raises `KeyError` without it.
- The admin proposal page shows "First viewed <time>".
- Docs kept in step: schema, authorization (token rules, audit actor) and the
  design-system status table.

## Out of scope

- The accept or reject form, `proposal_acceptances`, decisions, staff
  notification, `ProposalMailer.accepted` and "the link stops working after a
  decision" (22c). 22b's token rule already ends the link when the status
  leaves `sent`/`viewed`, so 22c only adds the statuses.
- The `expired` status, `ProposalExpiryJob` and revisions (22d).
- Opening a proposal from the client portal for existing portal users (OD-06
  step 2, second sentence). That belongs to the portal proposal screens.
- Downloading the PDF from the review page. The PDF is attached to the issued
  email.
- Resending the email or sending a fresh link (see Notes: known gap).
- A lead timeline entry or a staff notification on first view. The plan has
  neither. Staff see the status and the first-view time.
- Rate limiting the review route. The token is signed and cannot be guessed,
  and the invitation route has none either.

## Build loop

Config: `workflow.stepReview: "feature"`, `workflow.checkpointCommits: "disabled"`.
Build all four steps in order. Before a step is done, run that step's focused
specs and `bin/rubocop`. Then send one review packet for the whole feature and
make no checkpoint commits. `/complete` creates the single feature commit on
`feature/proposal-review-link`.

## Build steps

- [x] **Step 1 - Viewed status, review token and first view on the model.**
  - Migration `AddFirstViewedAtToProposals`: `first_viewed_at` (datetime, null)
    and check `proposals_viewed_check`: `status <> 'viewed' OR first_viewed_at IS NOT NULL`.
    Commit `db/schema.rb` with it.
  - Same migration (owner decision 2026-12-15, see Decisions): widen
    `audit_logs_actor_label_check` to add `recipient`. `AuditLog`'s
    `actor_label` enum gains `recipient: "recipient"`.
  - `Proposal`: the status enum gains `viewed`, `CHANGEABLE_AFTER_ISSUE` gains
    `first_viewed_at`, and the model gets `REVIEW_LINK_LIFETIME = 30.days`,
    `generates_token_for :review`, `.find_for_review(token)`,
    `#open_for_review?` and `#record_first_view`, as set out in Data / contracts.
    Update the class comment's sub-feature sentence.
  - `StatusBadgeHelper`: `viewed` joins `badge-info` next to `sent`.
  - Factory: a `:viewed` trait on top of `:issued`.
  - Done when model specs prove each of these:
    - The token resolves for `sent` and `viewed` proposals, including on the
      expiry day.
    - It returns nil for a draft, a tampered token, a token for another purpose,
      a token older than 30 days, the day after `expires_on`, and garbage.
    - A token made while `sent` still works after the first view.
    - `record_first_view` moves `sent` to `viewed` once, sets `first_viewed_at`
      and writes one `proposal.viewed` audit with the request's IP address and
      user agent.
    - A second call, or a call on a stale in-memory copy that another view
      already moved, changes nothing and writes no audit.
    - A viewed proposal still refuses changes to its terms.
    - The database refuses `viewed` without `first_viewed_at`.
    - `bundle exec rspec spec/models/proposal_spec.rb spec/helpers` passes.

- [x] **Step 2 - Review page.**
  - Route `resources :proposal_reviews, param: :token, only: :show`, placed by
    the invitations route.
  - `ProposalReviewsController` uses `allow_unauthenticated_access` and
    `layout "auth"`. `show` resolves `Proposal.find_for_review(params[:token])`,
    calls `record_first_view`, then renders `show` from `@proposal.snapshot`.
    When nothing resolves it renders `unavailable` with status 404.
  - `layouts/auth.html.erb` gets an opt-in wide card (for example
    `content_for :wide_card`, which switches `max-w-[26.25rem]` to `max-w-4xl`).
    Other auth pages stay unchanged.
  - `show` and `unavailable` both add
    `<meta name="robots" content="noindex, nofollow">` through `content_for :head`.
  - `TokenPathFilteringLogger::TOKEN_PATH` gains `proposal_reviews`.
  - Small snapshot formatters for quantity, tax line and milestone percentage
    go in a helper. Reuse `Proposal.format_basis_points` and match
    `ProposalPdf#quantity` and `#tax_line`.
  - Done when the request spec `spec/requests/proposal_reviews_spec.rb` proves:
    - A valid token returns 200 with no sign-in. The page shows the snapshot's
      number, title, agency, recipient, client, project text, commercial terms,
      line items, totals, milestones and terms, even after the live record's
      columns were changed with `update_columns`. The proposal becomes `viewed`
      with one audit.
    - A second visit writes no second audit.
    - A crafted snapshot title and terms render escaped.
    - The noindex meta is present.
    - A tampered token, a garbage token, a draft's token, an expired token
      (`travel` 31 days) and a token used the day after `expires_on` each
      return 404 with the unavailable message and change nothing.
    - `spec/config/token_path_log_filter_spec.rb` proves
      `/proposal_reviews/<token>` logs as `[FILTERED]`.

- [x] **Step 3 - Link in the issued email, first view on the admin page.**
  - `ProposalMailer#issued` builds
    `proposal_review_url(@proposal.generate_token_for(:review))` while it
    renders.
  - The HTML part gets a "Review the proposal online" link. The text part gets
    the bare URL. Both get the sentence "The link works for 30 days, or until
    the expiry date if that is sooner." Build "30 days" from
    `Proposal::REVIEW_LINK_LIFETIME`, not `distance_of_time_in_words`, which
    says "about 1 month". Keep "The proposal is attached as a PDF."
  - `admin/proposals/show.html.erb`: after "Issued <date>", add
    "· First viewed <time>" when `first_viewed_at` is set. Use a `<time>` element
    and the `en-NZ` long time format.
  - The mailer preview still works.
  - Done when:
    - The mailer spec proves both parts contain a `/proposal_reviews/` URL whose
      token resolves through `Proposal.find_for_review` to this proposal.
    - The lifetime sentence is in both parts.
    - The `/admin/proposals/:id` request spec shows "First viewed" and the
      Viewed badge for a viewed proposal, and no "First viewed" for a `sent` one.
    - The lead page and the organisation Proposals tab render a viewed proposal
      without error.

- [x] **Step 4 - Browser journey and docs.**
  - `spec/system/proposal_review_spec.rb`: issue a proposal, take the review URL
    from the delivered email, visit it signed out, see the proposal, then run
    `expect_wcag_clean`. Visit a tampered link, see the unavailable page, then
    run `expect_wcag_clean`.
  - Docs:
    - `docs/database-schema.md`: `first_viewed_at` and `proposals_viewed_check`
      added in 22b, and `actor_label` gains `recipient` in the audit_logs table.
    - `docs/authorization.md`: a Proposal review token row in the §6 table
      (purpose, lifetime, invalidation, log filtering), and in the actors table
      the recipient acting through a signed link.
    - `docs/design-system.md` §8: `viewed` in the In progress group.
  - Done when `bundle exec rspec spec/system/proposal_review_spec.rb` passes and
    `bin/ci` is green.

- [x] **Step 5 - Repair independent-review findings F-52 and F-53** (user
  request at the final handoff, 2026-12-16).
  - F-52: `ProposalReviewsController` serves HTML only
    (`before_action { request.format = :html }`). A `.json` suffix or an
    `Accept: application/json` header no longer bypasses the single 404 page,
    and a good link no longer records a view without showing the page.
  - F-53: new `spec/helpers/proposal_reviews_helper_spec.rb` covers
    `snapshot_quantity` ("2.0" shows as "2", "1.5" stays "1.5", "1.25" stays
    "1.25"), `snapshot_tax_label` and `snapshot_date`. The request spec checks
    the Quantity cells of the line-items table for a quantity the formatter
    changes. It drops the `"1.5"` text match that the logo SVG already
    satisfied.
  - Done when:
    - The request spec proves a bad link with `.json`, and a bad link sent with
      `Accept: application/json`, both return the 404 unavailable page.
    - A good link with `.json` returns 200 with the review page and records one
      view.
    - The helper spec passes, and the request spec's Quantity cells read "2"
      and "1.25".
    - F-52 and F-53 are marked `fixed` with a Resolution.
    - `bin/ci` is green.

## Files / areas

- `db/migrate/<timestamp>_add_first_viewed_at_to_proposals.rb`, `db/schema.rb`
- `app/models/proposal.rb`, `app/models/audit_log.rb`
- `app/helpers/status_badge_helper.rb`, plus a snapshot formatting helper
  (new `app/helpers/proposal_reviews_helper.rb` or `ProposalsHelper`)
- `config/routes.rb`
- `app/controllers/proposal_reviews_controller.rb` (new)
- `app/views/proposal_reviews/show.html.erb`, `unavailable.html.erb` (new)
- `app/views/layouts/auth.html.erb` (opt-in wide card)
- `config/initializers/token_path_log_filter.rb`
- `app/mailers/proposal_mailer.rb`, `app/views/proposal_mailer/issued.{html,text}.erb`
- `app/views/admin/proposals/show.html.erb`
- `spec/helpers/proposal_reviews_helper_spec.rb` (new, Step 5)
- `spec/factories/proposals.rb`, `spec/models/proposal_spec.rb`,
  `spec/requests/proposal_reviews_spec.rb` (new), `spec/requests/admin/proposals_spec.rb`,
  `spec/mailers/proposal_mailer_spec.rb`, `spec/config/token_path_log_filter_spec.rb`,
  `spec/system/proposal_review_spec.rb` (new), `spec/mailers/previews/proposal_mailer_preview.rb` (check only)
- `docs/database-schema.md`, `docs/authorization.md`, `docs/design-system.md`

## Data / contracts

- **Route:** `GET /proposal_reviews/:token` maps to
  `ProposalReviewsController#show`, with helpers `proposal_review_path` and
  `proposal_review_url`. 22c nests `resource :decision` under it (project-plan
  §5), so keep the `param: :token` resource shape.
- **Token:** `generates_token_for :review, expires_in: REVIEW_LINK_LIFETIME`.
  The block returns `sent? || viewed?`. The value is embedded as plaintext JSON
  and is not sensitive. It stays `true` across the first view and becomes
  `false` once 22c or 22d move the status on, which kills every outstanding
  link (architecture threat table: tokens invalidated by state changes).
  - The token is made only while the mailer renders and is never stored.
    `email_deliveries` has no body column.
  - The `:token` parameter is already in `filter_parameters`, and this feature
    filters the path segment.
  - Never put the token in audit metadata.
- **Resolution:** `Proposal.find_for_review(token)` uses
  `find_by_token_for(:review, token)`, which returns nil for a bad signature,
  the wrong purpose, a lifetime over 30 days, a changed embedded value or an
  unknown id. It then keeps the proposal only when `open_for_review?` holds:
  `(sent? || viewed?) && expires_on >= Date.current`.
  - "Today" is in the app zone, Pacific/Auckland, and the expiry day itself
    still works, matching 22a's issue rule ("expiry of today or later").
  - The link therefore works for 30 days or until `expires_on`, whichever is
    sooner.
- **First view:** `Proposal#record_first_view` runs `with_lock`, which reloads
  the row.
  - If the proposal is still `sent`, it saves `status: "viewed"` and
    `first_viewed_at: Time.current` through the model, so
    `issued_terms_unchanged` still guards everything else. It then writes
    `AuditLog.record!(action: "proposal.viewed", actor_label: "recipient",
    auditable: self, client_organization:, metadata: { "number" => number })`.
  - In any other status it does nothing.
  - It locks only the proposal row.
  - It returns nothing callers depend on.
- **Persisted:** `proposals.first_viewed_at` is a timestamptz and may be null.
  The check `proposals_viewed_check` is
  `status <> 'viewed' OR first_viewed_at IS NOT NULL`. A later status keeps the
  first-view time. The status column's check already allows `viewed` (22a).
- **Responses:**
  - A good link returns 200 HTML in the auth layout with the wide card and
    noindex.
  - Every failure returns 404 with the same page: h1 "This link isn't
    available" and the text "This proposal link is invalid or has expired. If
    you still need to review the proposal, contact TechDrive." Nothing reveals
    which check failed.
  - Unexpected errors use the standard Rails error pages.
- **Review page content:** everything comes from the snapshot, never the live
  record. Each item below is shown only when the snapshot has it:
  1. h1 with the title, plus the number and "From <agency name>".
  2. Prepared for: the recipient's name and email, the client's name, address
     lines and country.
  3. Project: scope, deliverables and timeline.
  4. Commercial terms: billing model (humanized), currency, the expiry date in
     long format, and payment terms.
  5. The line items table: description, quantity, unit amount, amount.
  6. Totals: subtotal, the tax line ("GST (15%)" or "No tax"), and the total.
  7. The milestones table: title with description, due date or "Not set", a
     percentage column only for a percentage split, and amount.
  8. Terms and conditions.
  9. Agency contact: "Questions? Contact <agency> at <email or phone>", only
     when the snapshot has an email or phone.

  Optional empty parts are left out, as the PDF leaves them out. Amounts use
  `components/amount` with the snapshot currency.
- **Email:** both parts add the review link and the lifetime sentence. The
  subject and the PDF attachment are unchanged.

## Testing

`bundle exec rspec` is the gate and Browser tests exist. Baseline, observed on
`main` at `cb1eaeb` before this spec: `bin/ci` was green, with RuboCop,
bundler-audit, importmap audit and Brakeman clean and RSpec at 1876 examples,
0 failures.

- Model: `spec/models/proposal_spec.rb` covers the token matrix, expiry-day
  edges, the first view, its idempotence, the stale-copy re-check under the
  lock, the read-only terms and the check constraint. Freeze time with `travel_to`.
- Audit: a `recipient`-label audit row saves, which proves the widened
  constraint.
- Request: `spec/requests/proposal_reviews_spec.rb` covers a good link, a
  second visit, escaping, noindex, each failure mode as 404 with no state
  change, and rendering from the snapshot after the live record changes.
- `spec/requests/admin/proposals_spec.rb` covers the first-view line and the
  Viewed badge.
- Mailer: `spec/mailers/proposal_mailer_spec.rb` covers the link in both parts,
  that the token resolves, and the lifetime sentence.
- Log filter: `spec/config/token_path_log_filter_spec.rb`.
- Browser: `spec/system/proposal_review_spec.rb` runs the email-to-page journey
  and the unavailable page, with `expect_wcag_clean` on both.
- Final gate: `bin/ci`.

## Notes for the AI

- Escape all snapshot text through ERB. Long text uses
  `whitespace-pre-line break-words`, as `admin/proposals/show` does. Never use
  `raw`, `html_safe` or `simple_format`, and never link snapshot text
  automatically. The page has one h1, h2 per section with no skipped levels,
  and tables with captions through `components/table`.
- The page reads only `@proposal.snapshot` and loads no associations, so there
  is no N+1 risk.
- `find_by_token_for` (non-bang) already returns nil for bad tokens, so the
  controller needs no `rescue`. If the garbage-token spec shows it raising,
  rescue only `ActiveSupport::MessageVerifier::InvalidSignature`.
- A retried email send makes a new token while it renders. That token is valid
  30 days from that send, which is fine.
- **Known gap, out of scope:** a proposal whose expiry is more than 30 days
  after the email loses its link before it expires, and 22b gives staff no way
  to send a fresh link. Mention it in the review handoff. It is a candidate for
  22d or a `/fix`.
- **Known limitation:** an email security scanner that pre-fetches links with
  GET counts as the first view. OD-06 defines opening the link as the view, so
  22b keeps that and does not add a JavaScript beacon or a POST.
- `allow_unauthenticated_access` skips only sign-in. A signed-in administrator
  with a pending MFA challenge is still sent to the challenge, as on the
  invitation page. That is harmless.
- Don't add `viewed` handling anywhere that already branches on `draft?`.
  Issued means "not draft" throughout, and the PDF job, the read-only rules and
  the downloads already work for any issued status.

## Decisions

1. **Audit actor for the recipient: `recipient`** (owner decision at spec
   review, 2026-12-15).
   - `audit_logs.actor_label` gains `recipient` alongside `user`, `system`,
     `stripe` and `resend`. The change is a check-constraint migration, the
     enum value, and docs in `database-schema.md` and `authorization.md` §actors.
   - The recipient's first view uses it here, and 22c's accept and reject reuse it.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":18716,"specSha256":"83702219c6e6dc64184829e9406caa37e14f5996b3d831d323e50b9e0f0ab197","branch":"refs/heads/feature/proposal-review-link","head":"6e2b096ac79d8db1ba45c6e85a7aa4438ed5191e","baseRef":"refs/heads/main","baseCommit":"cb1eaebd022b898c1aafa2d7056bd5af7bf7bde0","sourceTree":"74e49293c541ab0ec741e8c2d911ba93fedbb4fa","landing":"local-merge","absentOptional":[]} -->

## Findings

### 22b/F-52 [P3] closed - A review link requested as JSON answers 500 when bad, and records the first view and answers 406 when good

**File:** app/controllers/proposal_reviews_controller.rb:11 (also app/controllers/proposal_reviews_controller.rb:13, config/routes.rb:35)
**Found:** 2026-12-16 by /audit independent (scope: current; lens: quality)
**Why it matters:** The spec says every bad, expired or closed link gets one 404 page. The route keeps Rails' optional format (`/proposal_reviews/:token(.:format)`), but the controller has only HTML templates. A scratch request spec (outside the repo, with exceptions rendered as in production) showed what happens otherwise. `GET /proposal_reviews/garbage.json`, and the same path with `Accept: application/json`, raise `ActionView::MissingTemplate` from `render :unavailable` and answer 500 instead of 404. Rails maps that error to no status, so each such probe is also logged as a server error. For a good link, `GET /proposal_reviews/<token>.json` runs `record_first_view`, which moves the proposal to `viewed` and writes one `proposal.viewed` audit. It then answers 406, because `show` has no JSON template, so the first view is recorded without the page being shown. Nothing leaks, and a recipient's browser always asks for HTML. The impact is limited to bots, scanners and error noise.
**Suggested fix:** Serve this controller as HTML only. For example, add `before_action { request.format = :html }` to `ProposalReviewsController`, or add `format: false, defaults: { format: "html" }` to the route. Then every bad link gets the 404 page and a good one renders it. Add a request example for a bad link with `.json`. No current requirement is lost.
**Resolution:** Fixed in feature 22b step 5. `ProposalReviewsController` now forces HTML with `before_action { request.format = :html }` (app/controllers/proposal_reviews_controller.rb), so a bad link asked for with a `.json` suffix or an `Accept: application/json` header gets the 404 unavailable page, and a good `.json` link renders the review page with its one view. Covered by two new examples in `spec/requests/proposal_reviews_spec.rb`, which both fail with the fix removed (406 and `ActionView::MissingTemplate`). Closed 2026-12-16 by /audit independent (fresh subagent, target 6e2b096): re-examined `app/controllers/proposal_reviews_controller.rb:10`. The `before_action { request.format = :html }` runs before `show`, so `render :unavailable` and the implicit `show` render always resolve the HTML templates. The request spec's examples for a bad `.json` link (404, `text/html`, unavailable text, no audit), a bad link with `Accept: application/json` (404, unavailable text) and a good `.json` link (200, `text/html`, one `proposal.viewed` audit) pass. The repair adds no new path: the controller has one action, no forms and no other formats to serve.

### 22b/F-53 [P3] closed - The review page spec's quantity check passes whatever quantity is shown

**File:** spec/requests/proposal_reviews_spec.rb:32 (also app/helpers/proposal_reviews_helper.rb:5, app/views/layouts/shared/_logo.html.erb:9)
**Found:** 2026-12-16 by /audit independent (scope: current; lens: tests)
**Why it matters:** Step 2 asks the page's quantity to match `ProposalPdf#quantity`. The snapshot stores a quantity as `BigDecimal#to_s("F")`, so 2 is stored as `"2.0"`, and `snapshot_quantity` prints it as `2`. The only check on quantity is `"1.5"` in the request spec's `include` list, and every review page already contains `1.5`, because the auth layout's logo SVG has `rx="1.5"`. A scratch request spec (outside the repo) rendered a proposal whose only quantity is `2` and found `1.5` once, in the logo. The fixture's own snapshot text is also `"1.5"`, so a formatter that passed the text through unchanged would print the same thing. No spec would fail if the page printed `2.0`, `1.50`, or no quantity at all, and no helper spec covers `ProposalReviewsHelper`.
**Suggested fix:** Check the quantity where it is shown, using one that the formatter changes. For example, give a line quantity `"2"` and assert that its row's Quantity cell reads `2`, not `2.0`. Or add `spec/helpers/proposal_reviews_helper_spec.rb` with `snapshot_quantity("2.0") == "2"` and `snapshot_quantity("1.5") == "1.5"`. No current requirement is lost.
**Resolution:** Fixed in feature 22b step 5. The request spec dropped the `"1.5"` text match and now reads the line-items table's Quantity cells for quantities `"2"` (stored `"2.0"`) and `"1.25"`, expecting `2` and `1.25`. New `spec/helpers/proposal_reviews_helper_spec.rb` covers `snapshot_quantity`, `snapshot_tax_label` and `snapshot_date`. Closed 2026-12-16 by /audit independent (fresh subagent, target 6e2b096): re-examined `spec/requests/proposal_reviews_spec.rb:39-46`. It reads the first table's `tbody` rows, the line items, and compares each row's `th` and first `td` (the Quantity column of `components/table`) with `[["Hosting", "2"], ["Support", "1.25"]]`. A formatter that passed `"2.0"` through, padded `"1.25"` or dropped the quantity would fail it, and it no longer depends on text the logo already contains. The first example's `include` list no longer has `"1.5"`. `spec/helpers/proposal_reviews_helper_spec.rb` checks `"2.0"`, `"1.5"`, `"1.25"` and `"10.0"`, both tax labels and both date forms. Both specs pass.

## Independent review

**Status:** passed
**Target commit:** 6e2b096ac79d8db1ba45c6e85a7aa4438ed5191e
**Base commit:** cb1eaebd022b898c1aafa2d7056bd5af7bf7bde0
**Base ref:** main
**Spec hash:** 83702219c6e6dc64184829e9406caa37e14f5996b3d831d323e50b9e0f0ab197
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-15T23:29:19Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-15T23:36:10Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`: pass (HEAD, merge base and spec hash match the request; only `blueprint/context/review.md` differed; the spec is tracked, so no snapshot applies)
- `bin/rubocop`: pass (388 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- `bundle exec rspec spec/models/proposal_spec.rb spec/models/audit_log_spec.rb spec/helpers spec/requests/proposal_reviews_spec.rb spec/requests/admin/proposals_spec.rb spec/mailers/proposal_mailer_spec.rb spec/config/token_path_log_filter_spec.rb spec/system/proposal_review_spec.rb`: pass (273 examples, 0 failures)
- `bundle exec rspec`: pass (1913 examples, 0 failures, system specs included)
- `RAILS_ENV=test bin/rails runner <scratch script outside the repo>`: pass (200 review tokens: no `+`, `/`, `=` or `.`, and no percent-escaping in the path, so the route's `:token` segment, the log filter and the mailer spec's `CGI.unescape` are safe)
- `bundle exec rspec <scratch probe spec outside the repo>`: pass (5 examples: first view of an amount-split schedule, first view of an hourly taxed proposal whose lead was archived after issue, a HEAD request, a link over 30 days old with a later expiry date, response headers)
- `bin/bundler-audit`, `bin/importmap audit`: unavailable (not run: they consult advisory data, and the delta changes no Gemfile, Gemfile.lock or importmap)

## Evidence

- Reviewed the whole `cb1eaeb..6e2b096` delta (30 files) against the verified spec: migration and schema, `Proposal` (token, `find_for_review`, `open_for_review?`, `record_first_view`, `CHANGEABLE_AFTER_ISSUE`), `AuditLog`, `StatusBadgeHelper`, `ProposalReviewsHelper`, `ProposalReviewsController`, both review views, the auth layout, the route, the token log filter, `ProposalMailer#issued` and both templates, the admin proposal page, factories, specs and the three docs. Followed callers and contracts in `ProposalSnapshot`, `ProposalPdf#quantity`/`#tax_line`, `ProposalItem`/`ProposalMilestone#readonly?`, `components/table`, `components/amount`, `Authentication`, `TracksDelivery`, `GenerateDocumentPdfJob` and `filter_parameter_logging.rb`.
- Security: the token is purpose-scoped and signed, expires in 30 days and embeds `sent? || viewed?`. `find_for_review` adds the expiry-date check in Pacific/Auckland. Every failure renders the same 404 template. The path segment is filtered from the "Started" line, and `:token` is already in `filter_parameters`. The token is stored nowhere (`email_deliveries` has no body column) and is not in audit metadata. All snapshot text is ERB-escaped, `safe_join` escapes the phone, and nothing uses `raw`, `html_safe` or `simple_format`. Responses are `Cache-Control: private` with `Referrer-Policy: strict-origin-when-cross-origin`, and both pages are noindex.
- Data integrity: `record_first_view` re-checks `sent?` under `with_lock` and saves through the model, so `issued_terms_unchanged` still guards the terms. The stale-copy spec fails if the lock's reload is removed. `proposals_viewed_check` and the widened `audit_logs_actor_label_check` are reversible, and existing rows cannot violate them.
- Performance: a view costs one token verification, one lookup by id and one `SELECT ... FOR UPDATE`. Only the first view also loads lines, milestones and the party and writes one audit row. The page reads only the snapshot, so there is no N+1.
- Tests: every Done-when item in Steps 1 to 5 has a passing example. Observation, not a finding: the request example "gets it once the link is more than 30 days old" also passes because its proposal expired on 2027-01-14. The model example "works for 30 days, and not after" (expiry 2027-01-31) isolates the lifetime, and the probe confirmed the request-level 404.
- F-52 and F-53 re-examined against the repaired code and closed (see the ledger).

## Findings

- F-52 [P3]: fixed -> closed
- F-53 [P3]: fixed -> closed
- No new findings. F-26, F-49 and F-51 (P3, open) were re-examined in in-scope files and are unchanged.

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run (no dependency changes in the delta); `bin/ci` as a single command was not run, but its RuboCop, Brakeman and RSpec stages were run individually and passed.
- Known gap in the spec, out of scope: a proposal whose expiry date is more than 30 days after the email loses its link first, and 22b gives staff no way to send a fresh link. Candidate for 22d or a `/fix`.
- Known limitation in the spec: anything that fetches the link counts as the first view. A probe confirmed that a HEAD request also records it, so email security scanners can mark a proposal viewed.
- App-wide `allow_browser versions: :modern` also applies to this public link, so a recipient on an older browser gets the unsupported-browser page (the PDF is still attached to the email). This setting was in place before the feature, and the invitation page shares it.
- Check was not required and was not run. The browser journey is covered only by `spec/system/proposal_review_spec.rb`.

## Try it now

Run or do:

1. Start the app with `bin/dev`, then sign in at http://localhost:3000/login as `admin@example.test` with password `development-only-password`. The sign-in code arrives at http://localhost:3000/letter_opener.
2. Issue a proposal as in feature 22a. From http://localhost:3000/admin/leads, open a lead at New, Contacted or Qualified and click **Draft proposal**. Fill in the recipient, the title, an **Expiry date** of today or later and one line item, then click **Save draft**, **Issue proposal** and **Issue and email**.
3. Open the email at http://localhost:3000/letter_opener. If it isn't there yet, refresh after a few seconds. Copy the **Review the proposal online** link and open it in a private browser window.
4. Back in your signed-in window, reload the proposal's preview.
5. In the private window, open http://localhost:3000/proposal_reviews/not-a-real-token.

Expected:

- The email has the review link, the sentence "The link works for 30 days, or until the expiry date if that is sooner." and `PRO-2026-NNNN.pdf` still attached.
- The link opens the proposal with no sign-in. "Proposal PRO-2026-NNNN from <agency name>" sits above the title. Below it come Prepared for, the line items with their totals, and the rest of the terms as issued.
- The preview shows a **Viewed** badge, and the line under the title reads "PRO-2026-NNNN · Issued <today's date> · First viewed <date and time>". Opening the link again leaves that time unchanged.
- The made-up link shows "This link isn't available" and "This proposal link is invalid or has expired. If you still need to review the proposal, contact TechDrive.", with no sign-in asked for.

This proves:

The issue email carries a working review link that needs no account. The first view moves the proposal from Sent to Viewed and records when it happened. A bad link gets the single 404 page, which doesn't say why the link failed.
