# Feature: Proposal accept or reject

**From build-plan:** feature 22c
**Build attempt:** 1
**Status:** verified
**Branch:** feature/proposal-accept-or-reject

## Goal

The recipient of an issued proposal can accept it or reject it from the
review page behind the signed link (OD-06 steps 4 to 6). To accept, they
confirm their full name and email address and tick an acknowledgement of the
terms. To reject, they confirm the same identity and may give a reason. The
decision is recorded once, with the time, IP address, browser and the exact
terms digest, in `proposal_acceptances` and `audit_logs`. The proposal moves
to Accepted or Rejected, staff are emailed, and the link stops working. The
accepted terms never change.

## In scope

- A `proposal_acceptances` table and `ProposalAcceptance` model. There is one
  decision per proposal, and a row never changes once written.
- On `proposals`: `accepted_at` and `rejected_at`, one check for each, and the
  `accepted` and `rejected` statuses in the model's enum.
- `Crm::ProposalAcceptance`, which runs under the proposal's row lock. It
  checks the status and expiry, checks the snapshot digest, writes the
  decision row, moves the status, sets the decision time and writes the audit
  entry. After the commit it queues the staff email.
- A decision area at the end of the review page:
  - an accept form: full name, email address, the terms tick box, and
    **Accept proposal**;
  - a reject form inside a native `<details>`: full name, email address, an
    optional reason, and **Reject proposal**.
- `POST /proposal_reviews/:token/decision` records the decision. It then
  redirects to `GET /proposal_reviews/:token/decision`, which shows the
  confirmation once.
- Every bad, expired, closed or already-decided link, and every tampered
  digest, gets the existing 404 page, the same as feature 22b.
- `ProposalMailer.accepted` and `ProposalMailer.rejected` go to the agency
  inbox, `ADMIN_NOTIFICATION_EMAIL` (Decisions 1 and 2). Each delivery is
  logged through `TracksDelivery`.
- The admin proposal page shows the decision. The status badge reads
  Accepted or Rejected there, in the proposals list, on the lead page and on
  the organisation's Proposals tab.
- The signer's name and the reason are filtered from request logs. The
  decision path's token segment is filtered by the existing log filter, and
  a spec proves it.
- Docs: `docs/database-schema.md`, `docs/authorization.md`,
  `docs/integrations.md` and `docs/architecture.md` §6.3.

## Out of scope

- Lead conversion and the Won stage (feature 23). OD-06 step 6 makes
  conversion an explicit staff action. A decision changes no lead stage and
  adds no lead timeline entry; the lead page shows the proposal's new badge.
- `ProposalExpiryJob`, the `expired` status and revisions (feature 22d).
- Deciding from the client portal, and the documented
  `proposal_acceptances.user_id` column. That column is added by the portal
  feature that writes it.
- In-app (bell) notifications. `Notification::EVENTS` and PRD §16 have no
  proposal event, so the staff notification is the email.
- A confirmation email to the recipient, and any way to change or withdraw a
  decision.
- Rate limiting the decision endpoint. Only a valid signed token reaches the
  form, a proposal takes one decision, and an invalid submission writes
  nothing.

## Build loop

`workflow.stepReview` is `feature`, so the steps run in order without a
pause after each one. Each step ends with its focused specs passing. After
the last step, `bin/ci` runs once, followed by one review packet.
`workflow.checkpointCommits` is `disabled`. `/complete` makes the single
feature commit. A decision writes public-facing data under a security
boundary, so the `when-sensitive` independent review is selected.

## Build steps

- [x] **Step 1 - Decision data and model.**
  - Add the migration `db/migrate/20261216090000_create_proposal_acceptances.rb`:
    - `proposal_acceptances` with the columns and checks in Data / contracts;
    - a unique index on `proposal_id` and a foreign key to `proposals` with
      no cascade;
    - `accepted_at` and `rejected_at` on `proposals`, with
      `proposals_accepted_check` and `proposals_rejected_check`.
  - Add `app/models/proposal_acceptance.rb`:
    - validations and normalization as in Data / contracts, and a
      `terms_accepted` acceptance check that applies only to an acceptance;
    - `readonly? = persisted?`.
  - In `Proposal`:
    - add `has_one :proposal_acceptance`;
    - add `accepted` and `rejected` to the status enum;
    - add `accepted_at` and `rejected_at` to `CHANGEABLE_AFTER_ISSUE`;
    - update the class comment.
  - Add factory traits `:accepted` and `:rejected`, each with its acceptance
    row, and a `proposal_acceptance` factory.
  - Done when: model specs prove each validation, both normalizations and
    that a saved decision is read-only. DB-level examples prove each of the
    four checks and the unique index. An accepted proposal still refuses any
    change to its terms, and its snapshot and digest are unchanged.
    `bin/rails db:migrate` and a rollback both run, and `db/schema.rb` is
    updated.

- [x] **Step 2 - `Crm::ProposalAcceptance`.** It is built from the proposal
  and the submitted attributes: `decision`, `signer_name`, `signer_email`,
  `terms_accepted`, `reason` and `snapshot_digest`. `call` returns
  `:accepted`, `:rejected`, `:invalid` or `:unavailable`.
  - Under `proposal.with_lock`:
    1. If `open_for_review?` is false, return `:unavailable`.
    2. If the submitted digest differs from `snapshot_digest`, return
       `:unavailable`.
    3. If `ProposalSnapshot.digest(snapshot)` differs from `snapshot_digest`,
       report it with `Rails.error.report` and return `:unavailable`.
    4. If the decision row is invalid, return `:invalid` with the errors on
       the row.
    5. Otherwise write the row (IP address and user agent from `Current`,
       `decided_at` now), update the proposal's status and timestamp, and
       write `proposal.accepted` or `proposal.rejected` as in Data /
       contracts.
  - After the commit, queue the staff email. A queue failure leaves the
    decision standing and is reported, through `TracksDelivery`.
  - Done when service specs prove each of these:
    - an acceptance and a rejection each write one row, one audit entry and
      one queued email;
    - the proposal moves with its timestamp, and its snapshot and digest are
      unchanged;
    - `:unavailable` with nothing written for: an expired proposal, a draft,
      a proposal already decided, a submitted digest that differs, and a
      stored snapshot that no longer matches its digest (also reported);
    - `:invalid` with nothing written for a missing name, a bad email, and an
      acceptance without the tick;
    - a reason sent with an acceptance is not stored;
    - in a `concurrency:` group, two decisions at once write one row, and
      the other returns `:unavailable`.

- [x] **Step 3 - Staff emails.**
  - Add `ProposalMailer.deliver_decision(acceptance)`, which sends `accepted`
    or `rejected` to the agency inbox (Decisions 1 and 2).
  - Move `admin_notification_email` from `EnquiryMailer` to
    `ApplicationMailer` and use it in both mailers. Update
    `config/environments/production.rb`'s error message, which today names
    only new enquiries.
  - The HTML and text templates show:
    - the number and title (from the snapshot) and who it was for;
    - the signer's name and email, and the decision time in the app time
      zone;
    - for a rejection, the reason, or "No reason given";
    - a link to the admin proposal page. The email carries no review link
      and no token.
  - Subjects: `Proposal PRO-2026-NNNN accepted: <title>` and
    `Proposal PRO-2026-NNNN rejected: <title>`. The title is shortened to one
    line as in `issued`. Signer text never appears in a subject.
  - Update the `ProposalMailer` comment and add previews for both actions to
    `spec/mailers/previews/proposal_mailer_preview.rb`.
  - Done when mailer specs prove the recipient, both subjects and both
    bodies. They also prove that signer text in HTML is escaped, that there
    is no token or review link, and that the delivery is logged.

- [x] **Step 4 - Decision forms, endpoint and confirmation.**
  - Route: nest `resource :decision, only: %i[ show create ], controller:
    "proposal_decisions"` under `resources :proposal_reviews`, as in
    `docs/project-plan.md` Phase 3 §5. It adds `show` for the confirmation.
  - Add `ProposalDecisionsController`:
    - `allow_unauthenticated_access`, the `auth` layout, and HTML only, as in
      the reviews controller (F-52);
    - `create` resolves the token with `Proposal.find_for_review`. A bad,
      expired or closed link, or `:unavailable`, renders
      `proposal_reviews/unavailable` with 404;
    - `:invalid` re-renders `proposal_reviews/show` with 422. The submitted
      form keeps its values and errors, the other form is fresh, and the
      reject `<details>` is open when the reject form has errors. No view is
      recorded again;
    - success sets `flash[:proposal_decision]` (the decision, number and
      agency name) and redirects 303 to the decision page;
    - `show` renders `proposal_decisions/show` from that flash. Without it,
      `show` renders the 404 page.
  - Review page: add the decision section from Data / contracts after the
    terms and before the "Questions?" line. Each form uses its own
    `namespace:`, so field ids are unique. Each carries the snapshot digest
    the page showed in a hidden field. The `ProposalReviewsController#show`
    sets both forms' defaults.
  - Filter `proposal_acceptance.signer_name` and `proposal_acceptance.reason`
    in `config/initializers/filter_parameter_logging.rb`. The email is
    already filtered by `:email`.
  - Done when request specs prove:
    - an acceptance and a rejection each record and redirect 303 to a
      confirmation that names the decision and number;
    - each invalid input answers 422 with its message and the entered
      values, writes nothing and adds no `proposal.viewed`;
    - a bad, expired or closed link, a reused link after a decision (both
      GET and POST), a tampered digest, and the confirmation without its
      flash each get the 404 unavailable page;
    - a JSON request gets HTML;
    - the decision path's token is filtered from the log, and the signer's
      name and reason are filtered from the parameters.
  - A system spec issues a proposal and opens the email link. It accepts
    with the tick, sees the confirmation and checks the proposal is accepted.
    It runs `expect_wcag_clean` on the review page, on an invalid submission
    and on the confirmation. A second example rejects with a reason through
    the `<details>`.

- [x] **Step 5 - Admin view and docs.**
  - `admin/proposals/show`:
    - the line under the title adds "· Accepted <date>" or
      "· Rejected <date>";
    - a "Recipient's decision" card shows the decision, name, email, time
      and, for a rejection, the reason or "No reason given";
    - all of it is escaped text.
  - Update the docs listed in In scope to match what was built.
  - Done when request specs prove:
    - the decision card for both decisions, with a crafted name escaped;
    - the Accepted and Rejected badges in the proposals list, on the lead
      page and on the organisation's Proposals tab.

## Files / areas

- `db/migrate/20261216090000_create_proposal_acceptances.rb`, `db/schema.rb`
- `app/models/proposal_acceptance.rb`, `app/models/proposal.rb`
- `app/services/crm/proposal_acceptance.rb`
- `app/mailers/application_mailer.rb`, `app/mailers/enquiry_mailer.rb`,
  `app/mailers/proposal_mailer.rb`, `app/views/proposal_mailer/accepted.{html,text}.erb`,
  `app/views/proposal_mailer/rejected.{html,text}.erb`,
  `config/environments/production.rb`
- `config/routes.rb`, `app/controllers/proposal_decisions_controller.rb`,
  `app/controllers/proposal_reviews_controller.rb`,
  `app/views/proposal_reviews/show.html.erb` (plus a decision partial if it
  keeps the page readable), `app/views/proposal_decisions/show.html.erb`,
  `config/initializers/filter_parameter_logging.rb`
- `app/views/admin/proposals/show.html.erb`
- Specs: `spec/models/proposal_acceptance_spec.rb`,
  `spec/models/proposal_spec.rb`, `spec/services/crm/proposal_acceptance_spec.rb`,
  `spec/mailers/proposal_mailer_spec.rb`, `spec/mailers/previews/proposal_mailer_preview.rb`,
  `spec/requests/proposal_decisions_spec.rb`, `spec/requests/admin/proposals_spec.rb`,
  `spec/config/token_path_log_filter_spec.rb`, `spec/system/proposal_decision_spec.rb`,
  `spec/factories/proposals.rb`, `spec/factories/proposal_acceptances.rb`
- Docs: `docs/database-schema.md`, `docs/authorization.md`,
  `docs/integrations.md`, `docs/architecture.md`

## Data / contracts

**`proposal_acceptances`.** UUID primary key, like every table (ADR-003).

| Column | Type | Rules |
|---|---|---|
| proposal_id | uuid ! | FK -> proposals, unique |
| decision | string ! | `accepted` or `rejected` (`proposal_acceptances_decision_check`) |
| signer_name | string ! | stripped, NUL removed; 1 to 100 characters (`Proposal::RECIPIENT_NAME_LENGTH`) |
| signer_email | string ! | stripped, lowercased, NUL removed; at most 255 (`Proposal::EMAIL_LENGTH`), `URI::MailTo::EMAIL_REGEXP` |
| reason | text | rejections only; blank becomes null; at most `Proposal::TEXT_LENGTH`; `proposal_acceptances_reason_check`: `decision = 'rejected' OR reason IS NULL` |
| snapshot_digest | string ! | the digest the recipient was shown, equal to `proposals.snapshot_digest` when written |
| ip_address | inet | `Current.ip_address` |
| user_agent | string | `Current.user_agent` |
| decided_at | timestamptz ! | |
| created_at | timestamptz ! | no `updated_at`: the row never changes, like `audit_logs` |

**`proposals`.**
- Adds `accepted_at` and `rejected_at` (timestamptz). Each equals the
  decision's `decided_at`.
- `proposals_accepted_check`: `status <> 'accepted' OR accepted_at IS NOT NULL`.
- `proposals_rejected_check`: `status <> 'rejected' OR rejected_at IS NOT NULL`.
- The status enum becomes `draft sent viewed accepted rejected`; 22d adds
  `expired`.
- The review token keeps embedding `sent? || viewed?`, so a decision kills
  every outstanding link.

**Labels and messages shown to the recipient.**
- Fields: "Full name" and "Email address". The tick box reads "I have read
  this proposal and accept its terms as shown above."
- An acceptance without the tick gets "The terms box must be ticked to accept
  the proposal". Rails puts the field's name first in every message, as the
  enquiry form's consent message does.
- The reason field is "Reason (optional)", with the hint "Tell <agency name>
  why, if you'd like to."
- Both forms start filled in with the snapshot's recipient name and email,
  and the recipient can change them. The values submitted are the ones
  recorded (Decision 3).

**Decision section of the review page.**
- `h2` "Accept or reject this proposal".
- One line under it: "Your decision records your name, email address, the
  time, your IP address and browser, and the exact version of the terms
  shown above. It is a click-to-accept record, not an electronic signature."
- The accept form, then a `<details>` whose `<summary>` is "Reject this
  proposal instead" and which holds the reject form.
- Buttons: **Accept proposal** (primary) and **Reject proposal** (outline).
  Turbo disables the button while a form is submitting, so a double click
  sends one request.

**Confirmation (`proposal_decisions/show`, from the flash).**
- Accepted: `h1` "Proposal accepted", then "You accepted proposal
  PRO-2026-NNNN from <agency>. <agency> has been told and will be in touch
  about the next steps."
- Rejected: `h1` "Proposal rejected", then "You rejected proposal
  PRO-2026-NNNN from <agency>. <agency> has been told."
- Both add "The link in your email no longer works. Keep the PDF attached
  to that email for your records."
- The page is noindex, like the review page.

**Audit.**
- Action `proposal.accepted` or `proposal.rejected`, `actor_label:
  "recipient"`, no actor, `auditable:` the proposal, `client_organization:`
  the proposal's.
- `metadata`: `number`, `snapshot_digest`, `proposal_acceptance_id`,
  `signer_name` and `signer_email`, per OD-06 step 4. The reason is stored
  only in `proposal_acceptances`.
- The IP address, user agent and request id come from `Current`, through
  `AuditLog.record!`.

**Routes.**
- `POST /proposal_reviews/:proposal_review_token/decision`
- `GET /proposal_reviews/:proposal_review_token/decision`
- Parameters: `proposal_acceptance[decision|signer_name|signer_email|terms_accepted|reason|snapshot_digest]`,
  permitted with `params.expect`. `reason` is used only for a rejection.

**Staff email.** To `ApplicationMailer.admin_notification_email`, the
agency inbox (Decision 1), for both decisions (Decision 2). The
`EmailDelivery` record is the `ProposalAcceptance`. Actions are `accepted`
and `rejected`.

## Testing

- Baseline before this spec: `bin/ci` on main (`c398db4`) passed, 1913
  examples and 0 failures.
- Each step's focused specs: `bundle exec rspec <files>`.
- Concurrency uses the existing `concurrency:` metadata. List every table the
  group writes: `proposals`, `proposal_acceptances`, `audit_logs` and
  `email_deliveries`, plus any the setup needs.
- The system spec is in `spec/system/` and needs Chrome. It runs
  `expect_wcag_clean` on every page state it shows.
- Final gate: `bin/ci`. That covers RuboCop, the audits, Brakeman and the
  full RSpec suite, system specs included.

## Notes for the AI

- Inside `module Crm`, a bare `ProposalAcceptance` names the service itself.
  Write `::ProposalAcceptance` for the model.
- The token is the only authorization. Never take the proposal, its id, its
  status or the decision time from parameters. The decision comes from the
  form, but the service accepts only `accepted` or `rejected`, and a reason
  only with `rejected`.
- Keep feature 22b's rules:
  - one 404 page that never says which check failed;
  - HTML only;
  - the token is stored nowhere, including flash, audit metadata and email;
  - everything is escaped text, with no `html_safe`, `raw` or `simple_format`.
- Lock order is the proposal only. A decision doesn't touch the lead or the
  organisation, and archiving either after the issue doesn't block a
  decision, as for viewing in 22b.
- Expiry is `Date.current` in Pacific/Auckland, inclusive of the expiry
  date, through `open_for_review?`.
- Queue the email after the lock block, as `ProposalIssuance` queues its PDF
  job, so a rolled-back decision never emails.
- The flash value is a small hash with string keys. `layouts/shared/_flash`
  renders only `notice` and `alert`, so it never shows as a toast.
- Re-rendering `proposal_reviews/show` from the decisions controller needs
  `@proposal`, `@snapshot` and both form objects. Share how they are set up
  rather than copying it.

## Decisions

Answered by the product owner on 2026-12-16, each as recommended.

1. **Staff email recipient:** the agency inbox, `ADMIN_NOTIFICATION_EMAIL`,
   where new enquiries already go. The proposal's creator and every lead
   manager were the alternatives.
2. **Rejections email staff too:** `ProposalMailer.rejected` goes to the
   same inbox, with the reason, alongside `ProposalMailer.accepted`.
3. **Signer fields:** both forms start with the snapshot's recipient name
   and email. The recipient can change them, nothing is matched against the
   proposal's recipient, and the values submitted are recorded.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":19739,"specSha256":"053a5cfefce8faaebaa908333700fb003b384d33d2342bf05a06627aa3f4b114","branch":"refs/heads/feature/proposal-accept-or-reject","head":"0eea2d0f82428671fa093e75d7ed80fe0d807240","baseRef":"refs/heads/main","baseCommit":"c398db4d4da19bf101b8815b61d932acd684bfac","sourceTree":"bd7b1f2197a430cfe5ae578a7e3c18f4fee72d49","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** 0eea2d0f82428671fa093e75d7ed80fe0d807240
**Base commit:** c398db4d4da19bf101b8815b61d932acd684bfac
**Base ref:** main
**Spec hash:** 053a5cfefce8faaebaa908333700fb003b384d33d2342bf05a06627aa3f4b114
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-16T00:25:04Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-16T00:36:44Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`: pass, checked before the review and again before this receipt (HEAD, merge base and spec hash match the request; only `blueprint/context/review.md`, then also `blueprint/context/findings.md`, differed; the spec is tracked, so no snapshot applies)
- `bin/rubocop`: pass (397 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- `bundle exec rspec spec/models/proposal_acceptance_spec.rb spec/models/proposal_spec.rb spec/services/crm/proposal_acceptance_spec.rb spec/mailers/proposal_mailer_spec.rb spec/requests/proposal_decisions_spec.rb spec/requests/proposal_reviews_spec.rb spec/requests/admin/proposals_spec.rb spec/config/token_path_log_filter_spec.rb spec/models/email_delivery_spec.rb spec/mailers/enquiry_mailer_spec.rb`: pass (267 examples, 0 failures, concurrency example included)
- `bin/rails tailwindcss:build`: pass (git-ignored build output only)
- `bundle exec rspec spec/system/proposal_decision_spec.rb spec/system/proposal_review_spec.rb`: pass (3 examples, 0 failures)
- `bundle exec rspec`: pass (1975 examples, 0 failures, system specs included)
- `RAILS_ENV=test bin/rails runner <scratch row-count script outside the repo>`: pass (the test database had no rows before the runs and none after each one, so the real-transaction concurrency example and the probes left nothing behind)
- `bundle exec rspec <scratch request probe outside the repo>`: pass (7 examples: percentage and fixed-amount milestone schedules decide with 303; an unknown decision and an array-valued name answer 422 and write nothing; a valid link with no form answers 400 and writes nothing; an archived lead still decides; a decision whose audit write fails rolls back and queues no email; the email log names the notice `ProposalMailer#accepted`, F-52)
- `bundle exec rspec <scratch system probe outside the repo>`: pass (axe clean on the open reject form, on the reject form sent back with errors and on the rejected confirmation, F-53). A first attempt used a malformed email, which the browser's own validation blocked before submission; its failure screenshot in the git-ignored `tmp/capybara/` was deleted.
- `bin/bundler-audit`, `bin/importmap audit`: unavailable (not run: they consult advisory data, and the delta changes no Gemfile, Gemfile.lock or importmap)
- `bin/rails db:migrate:redo` (migration rollback): unavailable (not run, because it would rewrite the tracked `db/schema.rb`; reversibility was checked by reading the migration)
- `/check`: not run (not required by the request)

## Evidence

- Reviewed the whole `c398db4..0eea2d0` delta (42 files) against the verified spec: the migration and schema, `ProposalAcceptance`, `Proposal` (enum, `CHANGEABLE_AFTER_ISSUE`, `has_one`, review token), `Crm::ProposalAcceptance`, `ProposalDecisionsController` and the shared `prepare_review` in `ProposalReviewsController`, the decision partial, review page and confirmation, the route, the parameter and path log filters, the locale, `ApplicationMailer`, `EnquiryMailer`, `ProposalMailer` and its four templates and partials, the preview, `production.rb`, `ProposalsHelper`, the admin proposal page and controller, factories, specs and the four docs. Followed callers and contracts in `TracksDelivery`, `EmailDelivery`, the email log view, `AuditLog`, `Current` and `Authentication`, `TechDriveFormBuilder` and the field partial, `StatusBadgeHelper`, `ProposalSnapshot`, `ProposalItem`/`ProposalMilestone` recalculation, `GenerateDocumentPdfJob`, `Admin::ProposalPolicy`, the flash partial and auth layout, and `spec/support/concurrency.rb`.
- Security: the signed `:review` token is the only authority; `create` resolves it with `find_for_review`, and the service re-checks `open_for_review?`, the submitted digest and the stored snapshot's digest under the row lock. The proposal, its status and the decision time never come from parameters, `params.expect` permits six scalars, a reason is kept only for a rejection and the tick box only gates an acceptance. Every failure renders the one 404 template, and JSON is forced to HTML. The token is in no flash, audit metadata or email; the decision emails link only to the admin page. Signer text is ERB-escaped in the review page, admin card and HTML email, the form builder escapes the hint, and nothing uses `raw`, `html_safe` or `simple_format`. The name and reason are filtered as parameters and the email by `:email`; the decision path's token is filtered from the "Started" line. The "Redirected to" log line after a decision does contain the token, but it is written only after the commit that closes the link, so the logged token is already dead (the request spec proves reuse answers 404).
- Data integrity: the row, the status move with its timestamp and the `proposal.accepted`/`proposal.rejected` audit entry are written in one transaction under the proposal's lock, and the staff email is queued after it. The unique index, the decision and reason checks and the two proposal decision-time checks back the model. A saved row is read-only, and `issued_terms_unchanged` still refuses any terms change on a decided proposal. The probe confirmed that a rollback writes no row and queues no email. The migration uses only reversible `change` operations.
- Performance: a decision costs the token lookup, one `SELECT ... FOR UPDATE`, the line and milestone loads that `update!` already needs, and four inserts. The admin page preloads `proposal_acceptance`, and the lists read only `status`, so there is no N+1.
- Tests: every done-when in Steps 1 to 5 has a passing example, including the two-thread concurrency example. The concurrency group truncates only `proposal_acceptances` and `email_deliveries` rather than the four tables the spec's Testing section lists, but its `after` block deletes the other rows by id, and the row-count check found nothing left behind. Gaps are recorded as F-53.
- Open findings whose files the delta touched were re-examined and remain open: F-26 (`docs/authorization.md:335`), F-49 (`Proposal#update_draft`, unchanged) and F-51 (`Proposal#party`, now line 178, still no caller).

## Findings

- F-52 [P3]: open, the email log shows the decision emails as `ProposalMailer#accepted` and `ProposalMailer#rejected`
- F-53 [P3]: open, no axe check covers the reject form or the rejected confirmation
- F-26, F-49, F-51 [P3]: re-examined, still open
- No P0 or P1 finding

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run; the delta changes no dependencies.
- The migration's rollback was not run (it would rewrite the tracked `db/schema.rb`); it was checked by reading only.
- `/check` was not run (not required). Browser evidence comes from the system specs and probes, which run with Rails' test-mode CSRF protection off, so the authenticity token on the public decision forms is exercised only by standard Rails behaviour, not by a spec.
- A valid link posted with no `proposal_acceptance` parameters answers Rails' 400 page rather than the 404 page. It reveals nothing a GET of the same link does not, and only a crafted request reaches it.
- No rate limit on the decision endpoint, as the spec scopes out.

## Try it now

Run or do:

1. Start the app with `bin/dev`, then sign in at http://localhost:3000/login as `admin@example.test` with password `development-only-password`. The sign-in code arrives at http://localhost:3000/letter_opener.
2. Issue a proposal as in features 22a and 22b. From http://localhost:3000/admin/leads, open a lead and click **Draft proposal**. Fill in the recipient, the title, an **Expiry date** of today or later and one line item, then click **Save draft**, **Issue proposal** and **Issue and email**.
3. Open the issue email at http://localhost:3000/letter_opener and open its **Review the proposal online** link in a private browser window.
4. Under "Accept or reject this proposal", the name and email are already filled in. Click **Accept proposal** without ticking the box. Then tick "I have read this proposal and accept its terms as shown above." and click **Accept proposal** again.
5. Reload the private window. Then reload the proposal's page in your signed-in window, and check http://localhost:3000/letter_opener.

Expected:

- Without the tick, the page comes back with "The terms box must be ticked to accept the proposal" and nothing is saved.
- With the tick, the page shows "Proposal accepted", "You accepted proposal PRO-2026-NNNN from <agency name>." and "The link in your email no longer works."
- Reloading the link shows "This link isn't available".
- The admin page has an **Accepted** badge. The line under the title ends "· Accepted <today's date>", and a "Recipient's decision" card shows Accepted, the time, the name and the email.
- A new email, "Proposal PRO-2026-NNNN accepted: <title>", goes to admin@example.test, unless `ADMIN_NOTIFICATION_EMAIL` is set. It reads "<name> (<email>) accepted proposal …" and has an **Open the proposal** link to the admin page.

This proves:

The recipient can accept from the link without an account, and acceptance needs the tick box. The decision is recorded and shown to staff, the agency inbox is emailed, and the link stops working afterwards. To try a rejection, issue a second proposal and use **Reject this proposal instead**.
