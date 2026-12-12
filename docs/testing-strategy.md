# Testing Strategy

Unit, integration, system and security testing for TechDrive. Source:
PRD §23, §28.11, §28.19. Framework decision: ADR-002 (RSpec, chosen by the
product owner on 2026-10-25, replacing the PRD's "Rails test framework").

## 1. Tooling

| Layer | Tool |
|---|---|
| Runner | RSpec via `rspec-rails` (replaces the bare `rspec` gem currently in the Gemfile) |
| Data | `factory_bot_rails` factories in `spec/factories/`; a shared "world" built by a helper (§3) |
| Model, policy, service, job, mailer specs | `type: :model`, `:policy` (Pundit's built-in `permit` matcher), plain specs for services, `:job`, `:mailer` |
| Request (integration) specs | `type: :request` |
| System specs | `type: :system` with Capybara, `driven_by :selenium, using: :headless_chrome` |
| HTTP isolation | WebMock: all outbound HTTP blocked; Stripe and Resend calls stubbed |
| Time | `travel_to` / `freeze_time` (`ActiveSupport::Testing::TimeHelpers` included in RSpec config) |
| Jobs | `ActiveJob::TestHelper` and `have_enqueued_job` / `have_enqueued_mail` matchers |
| Accessibility | `axe-core-rspec` in selected system specs: `expect_wcag_clean` (`spec/support/axe.rb`) checks the whole page against WCAG 2.0, 2.1 and 2.2 A and AA |
| Static checks | RuboCop (omakase, plus `rubocop-rspec` if wanted), Brakeman, bundler-audit, importmap audit (already present) |
| Coverage | Not a gate. SimpleCov may be added later if wanted. |

Gems (development and test group): `rspec-rails`, `factory_bot_rails`;
test group: `capybara`, `selenium-webdriver`, `webmock`, `axe-core-rspec`. No other testing
gems without a recorded reason.

### 1.1 Layout

```text
spec/
  rails_helper.rb, spec_helper.rb
  support/          # world builder, auth helpers, Stripe signature helper, axe helper
  factories/
  models/ policies/ services/ jobs/ mailers/ requests/ system/ pdfs/
  mailers/previews/ # Action Mailer previews (preview_paths points here)
```

### 1.2 Commands (added to `AGENTS.md` in P1)

| Purpose | Command |
|---|---|
| All specs except system | `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"` |
| System specs | `bundle exec rspec spec/system` |
| Everything | `bundle exec rspec` |
| Local CI | `bin/ci` (extended in P1 with the spec step) |

An empty run must fail: RSpec is configured with
`config.fail_if_no_examples = true`.

## 2. Test pyramid

| Layer | What | Roughly |
|---|---|---|
| Model and value specs | validations, enums, transitions, money and tax maths, scopes | most specs |
| Policy specs | every policy, every actor, allow and deny | one file per policy |
| Service specs | conversions, issuance, payments, approvals, with concurrency cases | thorough |
| Job specs | idempotency, retries, state checks | per job |
| Mailer specs | recipients, subject, no secrets, text part present, delivery log row | per action |
| Request specs | authentication, authorization, params, status codes, redirects, Turbo Stream responses | per controller |
| System specs | the critical journeys only (PRD §23) | small, stable set |

System specs are slow and brittle, so they cover journeys, not every branch.
Branch coverage belongs in model, service and request specs.

## 3. Shared test world

A `spec/support/world.rb` helper (`let_it_be`-style memoised `let` blocks or
a `build_world` method) creates the standard data used by most specs (see
`authorization.md` §8):

- `admin`, `staff_alex` (member of `acme_website`),
  `staff_sam` (no projects), `staff_finance` (`can_view_finance`,
  `can_manage_finance`).
- Organisations `acme` (NZ, NZD) and `globex` (US, USD).
- For each organisation: an owner, a collaborator, a billing contact, an
  approver.
- Projects: `acme_website` (milestone billing, NZD), `acme_portal`
  (hourly, NZD), `globex_app` (fixed price, USD).
- Invoices in each status for each currency (from P6).

Factories use clearly fictional names and `example.test` addresses; no real
people or businesses. Factories build the minimum valid record; traits add
states (`:issued`, `:paid`, `:mfa_verified` for administrator sessions).

## 4. What to test by area

### 4.1 Unit specs (PRD §23 unit list)

| Area | Cases |
|---|---|
| Model validations | presence, formats, enum values, currency in list, country codes, cross-field rules (`due_on >= start_on`) |
| Money maths | line amounts with decimal quantities round half up; tax per line; totals equal the sum of lines; no float use; percentage schedules sum exactly to the agreed total (remainder on the last instalment), for example 30/40/30 and 50/50 of odd cent totals |
| Currency separation | multi-currency aggregates return one total per currency; formatting always includes the code |
| Billing logic | invoice status derivation (issued, partially paid, paid, overdue), outstanding calculation, credit notes reduce outstanding, voiding releases time entries and milestones |
| Lead conversion | creates or links organisation, project, membership; second call is a no-op; history preserved |
| Project status transitions | allowed and forbidden transitions for projects, milestones, tasks, change requests, proposals, invoices |
| Approval rules | only approvers or owners approve; only `submitted` milestones; one decision per round; quote version must match |
| Document numbering | sequential per type and year; concurrent issue does not duplicate (threaded spec with real transactions) |
| Snapshots | issuing freezes the snapshot; later changes to the client or settings do not change it; digest stable |

### 4.2 Request specs (PRD §23 integration list)

| Area | Cases |
|---|---|
| Authentication | sign in/out, wrong password, deactivated user, rate limit, password reset (generic responses), session expiry, session revocation, emailed MFA code (sent, verified, expired after 10 minutes, locked after 5 attempts, replaced on resend, resend rate limit), admin blocked until the session is verified |
| Authorization | per-route matrix from `authorization.md`; 404 for cross-organisation portal access; 403 for staff without flags |
| Enquiry submission | valid enquiry creates a lead and enqueues two emails; honeypot and too-fast submissions rejected; rate limit; consent required; email failure leaves the lead stored |
| Client invitations | invite creates user and membership; token expires; token single use; existing user gets a membership instead of a new account |
| Project workflows | create project, assign staff, milestones submit/approve, change request quote/approve, time entry approve |
| Invoice generation | from milestones, from approved time entries, fixed instalments; cannot add time entries already claimed; issue assigns number and snapshot |
| Stripe webhooks | valid signature processes; invalid signature 400; duplicate event processed once; out-of-order (`async_payment_succeeded` before `completed`) safe; refund updates state; livemode mismatch rejected |
| Bank payment verification | finance staff can record; others cannot; duplicate reference rejected; over-payment left unallocated; receipt created |
| Email delivery | delivery rows created, marked sent with provider ID (stubbed), failure marked failed after retries |

### 4.3 System specs (PRD §23 system list)

| Journey | Steps |
|---|---|
| Public enquiry | visit home, follow "Start a project" to the contact form, send it empty and see the error summary, fill it in and see the thank-you page (`spec/system/enquiry_spec.rb`); axe runs on the home page, the form, its error state and the thank-you page. The services and portfolio pages were removed from the public site |
| Admin lead conversion | sign in as admin, enter the emailed code, move lead through stages on the Kanban (and with the keyboard select), convert, see the new organisation and project |
| Staff project management | staff member creates tasks, logs time with the timer, submits a milestone |
| Client collaboration | client owner signs in, sees only their projects, sends a message that appears live for staff (two Capybara sessions), approves a milestone, submits a change request |
| Client invoice payment | client billing contact opens an invoice, starts payment (Stripe call stubbed, redirect asserted), webhook simulated, page updates to paid, receipt downloadable |
| Responsive navigation | admin and portal drawer on a 375 px viewport, public navigation drawer, keyboard-only navigation of menus |

### 4.4 Security specs (PRD §23 security list)

| Requirement | Spec |
|---|---|
| Clients cannot access other organisations | request specs over every portal route with another organisation's IDs; policy scope specs |
| Staff cannot access unauthorised projects | request specs for project, task, file, conversation, time-entry routes |
| Unauthenticated users cannot access protected resources | a spec that walks `Rails.application.routes` and asserts every `/admin` and `/portal` route redirects to sign-in |
| Duplicate webhooks do not duplicate payments | same event delivered twice, and two jobs racing on the same event (threaded spec) |
| Payment records cannot be manipulated through parameters | posting `amount_cents`, `currency`, `status`, `invoice_id` of another organisation to checkout and payment endpoints has no effect |
| Private files not publicly reachable | no private blob URLs in rendered HTML; download endpoints enforce policy |
| Internal content isolation | internal conversations, internal files and internal notes never appear in portal responses or client streams |
| CSRF | enabled outside webhooks (forgery protection is off in the test environment, so one spec re-enables it to confirm) |

### 4.5 Concurrency specs

Financial races (architecture §8.3) are tested with real transactions:
a `:concurrency` metadata tag that turns off `use_transactional_fixtures` for
that example group and truncates the touched tables afterwards, two threads
each with its own connection, synchronised
with a `Concurrent::CyclicBarrier` (from `concurrent-ruby`, already a Rails
dependency). Cases: double webhook, webhook plus bank transfer on the same
invoice, double issue of the same draft, double lead conversion, double
milestone approval.

The tag lives in `spec/support/concurrency.rb` (feature 21a). A group names
the tables it touches, for example
`describe "double issue", concurrency: %w[ document_sequences proposals ]`,
and those tables are truncated after each example, pass or fail. Keep
SpecWorld records out of these groups, because nothing rolls them back. The
first user is `spec/services/documents/number_allocator_spec.rb`.

## 5. External services in specs

- WebMock blocks every outbound request; specs that need Stripe stub the
  specific API call and assert its parameters (currency, amount in minor
  units, metadata).
- Webhook specs sign payloads with the test secret:

  ```ruby
  def stripe_signature_header(payload, secret: "whsec_test", time: Time.now)
    signature = Stripe::Webhook::Signature.compute_signature(time, payload, secret)
    Stripe::Webhook::Signature.generate_header(time, signature)
  end
  ```

- Resend is never called in specs (`:test` delivery). The provider ID path is
  tested by stubbing the delivery method's response.
- No real Stripe charges and no fake financial transactions in development
  data: seeds create draft invoices only; paid states in development come from
  Stripe test mode through `stripe listen`.

## 6. CI

P1 extends the existing `.github/workflows/ci.yml` with a `test` job:

- PostgreSQL service container matching production's major version.
- `bin/rails db:test:prepare`, then `bundle exec rspec` (Chrome is available
  on `ubuntu-latest` for system specs).
- Screenshots from failed system specs (`tmp/capybara`) uploaded as
  artifacts.
- Existing jobs (Brakeman, bundler-audit, importmap audit, RuboCop) stay.

`config/ci.rb` (`bin/ci`) gains the same spec step so local and remote CI
match.

## 7. Phase gate

A phase is complete only when, in this order:

1. `bundle exec rspec` passes locally, system specs included (output recorded
   in the phase summary, never claimed without running).
2. `bin/rubocop`, `bin/brakeman --no-pager`, `bin/bundler-audit`,
   `bin/importmap audit` pass.
3. Migrations run up, down and up again.
4. The phase's acceptance criteria in `project-plan.md` are checked off with
   evidence.
5. A manual keyboard and 375 px viewport pass of the phase's new screens.
