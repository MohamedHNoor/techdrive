# Decisions, Assumptions and Open Questions

This is the decision log for TechDrive. Other documents refer to entries
here by ID (`ADR-xxx`, `A-xx`, `OD-xx`).

- **Accepted** decisions follow directly from `PRD.md` or are standard Rails
  practice that does not change business behaviour.
- **Proposed** decisions are recommendations that need the product owner's
  confirmation before the phase that depends on them starts. Each one is
  reversible and names the phase that needs it.
- **Open** decisions are business or operational choices that must not be
  invented. Work that depends on them stops at the documented boundary.

Status as of 2026-10-25: planning baseline, nothing implemented.

---

## 1. Repository facts (inspected)

| Fact | Evidence |
|---|---|
| Rails 8.1.4.1, Ruby 3.4.13 | `Gemfile.lock`, `.ruby-version` |
| PostgreSQL with separate production databases for cache, queue and cable | `config/database.yml` |
| Solid Cache, Solid Queue, Solid Cable installed | `Gemfile`, `db/*_schema.rb` |
| Tailwind CSS v4 via `tailwindcss-rails` 4.6 / `tailwindcss-ruby` 4.3 | `Gemfile.lock` |
| daisyUI 5.7.50 vendored as plugin files | `app/assets/tailwind/daisyui.mjs`, `daisyui-theme.mjs` |
| Importmap, Propshaft, Turbo, Stimulus | `config/importmap.rb` |
| Kamal deploy scaffold with placeholder server and registry | `config/deploy.yml` |
| GitHub Actions: Brakeman, bundler-audit, importmap audit, RuboCop; no test job | `.github/workflows/ci.yml` |
| `bin/ci` runs setup, RuboCop, audits, Brakeman | `config/ci.rb` |
| No `test/` or `spec/` directory; `rspec` gem (not `rspec-rails`) added in the last commit | `Gemfile`, `git log` |
| One placeholder page (`pages#home`) and custom static error pages | `config/routes.rb`, `public/` |
| No application models, no `db/schema.rb`, no migrations | `db/` |
| Local PostgreSQL 14 (supports `gen_random_uuid()` natively) | `psql --version` |

---

## 2. Architectural decisions

### ADR-001 Rails monolith with server-rendered Hotwire UI - Accepted
Source: PRD §2, §28.5. No React, Next.js or SPA. Interactivity uses Turbo
Drive, Turbo Frames, Turbo Streams and Stimulus.

### ADR-002 RSpec with system specs - Accepted (product owner, 2026-10-25)
PRD §2 says "Rails test framework and system tests". The product owner chose
RSpec instead. The bare `rspec` gem already in the Gemfile is replaced by
`rspec-rails` (development and test group) in task P1-02, with
`factory_bot_rails` for test data, Capybara system specs with headless
Chrome, and WebMock. Specs live in `spec/`. Details in `testing-strategy.md`.
This changes tooling only; every PRD §23 test requirement still applies.

### ADR-003 UUID primary keys for all application tables - Accepted
Source: PRD §2.1, §18.8. Configure generators with
`primary_key_type: :uuid` before the first migration, so the authentication
generator and Active Storage tables are created with UUIDs too. Use
`gen_random_uuid()` (built into PostgreSQL 13+). Set
`self.implicit_order_column = :created_at` on `ApplicationRecord` so `first`
and `last` stay meaningful. Solid Queue, Cache and Cable keep their own schemas.

### ADR-004 Money as integer minor units plus explicit currency - Accepted
Source: PRD §11.2, §12.4, §18.8. Every amount column is `bigint` named
`*_cents` with a `currency` column (`char(3)`, check constraint `IN ('NZD',
'USD')`). No money gem; a small `Money`-free formatting helper and a
`Currency` value list are enough for two currencies. No arithmetic ever mixes
currencies; aggregate queries always `GROUP BY currency`.

### ADR-005 One internal namespace for administrators and staff - Accepted (product owner, 2026-10-25)
PRD §19 lists separate `admin/` and `staff/` namespaces. Both groups use the
same screens (projects, tasks, leads) with different permissions, so separate
controllers would duplicate code. Recommendation: a single `Admin::`
namespace mounted at `/admin` for every internal user, with Pundit deciding
what each user sees and can do. Administrator-only areas (staff management,
settings, finance, audit log) are still separate controllers inside it.
Client portal is `Client::` mounted at `/portal`. Public pages use
`Public::` at `/`. Webhooks use `Webhooks::`.

### ADR-006 ERB partial components, not ViewComponent - Accepted (product owner, 2026-10-25)
PRD §19 lists `app/components/`, which is the ViewComponent convention. The PRD
also says to avoid unnecessary dependencies. Recommendation: reusable
components are ERB partials under `app/views/components/` with strict locals
(`<%# locals: (...) -%>`), plus small helpers where a partial is overkill.
This keeps components testable through view and system tests without adding a
gem. Revisit only if partials become hard to maintain.

### ADR-007 Service objects only for multi-model workflows - Accepted
Source: PRD §2.1. Plain Ruby classes under `app/services/<domain>/` with a
single public `call` method, used for workflows that touch several models or
external APIs inside one transaction (lead conversion, proposal acceptance,
invoice issuance, payment recording, webhook processing, receipt issuance).
Simple CRUD stays in models and controllers. No service base-class framework.

### ADR-008 State transitions with Rails enums and explicit methods - Accepted
Statuses are string-backed Rails enums (`enum :status, {...}, validate: true`)
with a database check constraint on allowed values. Allowed transitions live in
one method per model (for example `Milestone#submit!`), raise on invalid
transitions, and are unit tested. No state-machine gem.

### ADR-009 Authentication: Rails generator, invitation-only accounts - Accepted
Source: PRD §2. Use `bin/rails generate authentication` (User, Session,
Current, Authentication concern, passwords). There is no public sign-up.
Accounts are created by an administrator (staff) or by invitation (client
users), using `generates_token_for :invitation`. The first administrator is
created by a rake task that reads credentials from the console, never from
committed seeds.

### ADR-010 Administrator MFA with email one-time codes - Accepted (product owner, 2026-10-25)
Source: PRD §21 requires admin MFA. The product owner chose emailed codes over
TOTP apps and passkeys. Design:
- After a correct password, an administrator's new session is created
  unverified and a 6-digit code (`SecureRandom`) is emailed with
  `deliver_now`, so sign-in never waits on the job queue.
- Only an HMAC digest of the code is stored, on the pending `sessions` row,
  with the send time and an attempt counter. The code expires after 10
  minutes, allows 5 attempts, and is replaced (old one invalid) when a new
  code is requested. Resends are rate limited (1 per minute, 5 per hour).
- Comparison uses `ActiveSupport::SecurityUtils.secure_compare` on digests.
- Until the code is verified, the session can reach only the MFA challenge
  and sign-out; `sessions.mfa_verified_at` unlocks `/admin`.
- Required for administrators only. No recovery codes: account recovery is
  the same email channel, and a locked-out administrator is restored by
  another administrator or the `techdrive:create_admin`-style console task.
- No new gems (`rotp` and `rqrcode` are not needed).

Trade-off accepted: anyone who controls an administrator's mailbox can pass
this factor, so administrator mailboxes must themselves be protected with
strong MFA. Email delivery must work before an administrator can sign in in
any non-development environment (Resend, OD-03); development uses file
delivery and Action Mailer previews. Passkeys or TOTP remain possible later
without schema changes to other tables.

### ADR-011 Authorization with Pundit, default deny - Accepted
Source: PRD §2, §28.9. `ApplicationPolicy` denies everything by default.
Every controller action calls `authorize` and every index uses
`policy_scope`, enforced with `after_action :verify_authorized` and
`verify_policy_scoped`. See `authorization.md`.

### ADR-012 Audit log as an application table written explicitly - Accepted
Source: PRD §18.7, §21. `audit_logs` rows are written by services and
controllers for security, commercial and financial events (not every column
change). No `paper_trail` dependency. The same table feeds activity timelines,
filtered by visibility. See `database-schema.md`.

### ADR-013 Issued documents are immutable snapshots - Accepted
Source: PRD §7, §11.5. Accepted proposals, issued invoices, receipts and
credit notes store a `snapshot` (`jsonb`) of the commercial details at the
moment of issue (agency details, client billing details, line items, tax,
totals, payment instructions). PDFs render from the snapshot. Corrections
happen through credit notes or voiding, never edits.

### ADR-014 Document numbering with locked sequence rows - Accepted
Invoice, receipt, credit-note and proposal numbers come from a
`document_sequences` table (one row per document type and year) incremented
with `SELECT ... FOR UPDATE` inside the issuing transaction. Numbers are
assigned only at issue time, so drafts never consume numbers and there are no
gaps from abandoned drafts. Format proposal: `INV-2026-0001`, `RCT-2026-0001`,
`CN-2026-0001`, `PRO-2026-0001` (format itself is changeable before P6).
The year is the calendar year of the issue in the app time zone
(Pacific/Auckland) unless the caller passes one, and the four-digit counter
widens past 9999 (`PRO-2026-10000`) instead of wrapping (feature 21a).

### ADR-015 Stripe Checkout, webhook-driven, one session per invoice - Accepted with proposals
Source: PRD §12. Payments are confirmed only by verified webhooks, stored in
`stripe_webhook_events` with a unique Stripe event ID, and processed in a
background job. Proposals inside this decision (confirm before P6):
- Stripe pays the **full outstanding balance** of one invoice. Partial
  payments come from bank transfers or from a client paying after a credit
  note. This removes amount-entry abuse and simplifies allocation.
- Card payments only at first, so payments settle synchronously.
  `checkout.session.async_payment_succeeded` / `_failed` are still handled
  defensively.
- Any amount received above the outstanding balance (for example two tabs
  paying at once) is recorded as an **unallocated payment** and raised to an
  administrator for refund or credit; it is never silently dropped.

### ADR-016 PDF generation with Prawn - Accepted (resolves PRD OD-5; confirmed 2026-12-14, feature 21d)
Prawn (plus `prawn-table`) is pure Ruby, needs no headless browser in the
Docker image, and produces deterministic documents. HTML-to-PDF libraries need
Chrome or wkhtmltopdf in production, which adds image size and an attack
surface. Issued documents' PDFs are generated in background jobs and stored as
Active Storage attachments on the document record (proposals from feature 22).
Draft proposal PDFs are the exception: rendered on request, marked as drafts
and never stored (feature 21d).

### ADR-017 Private files served through authorized controllers - Accepted
Source: PRD §10.4, §21. Active Storage's default blob routes use signed but
unauthenticated URLs. Private attachments (project files, messages, documents)
are only served by app controllers that authorize the request and then
redirect to a short-lived service URL (`expires_in: 5.minutes`). Public CMS
images use a separate public storage service. See `integrations.md`.

### ADR-018 Resend through Action Mailer, with a delivery log - Accepted
Source: PRD §14. `resend` gem as the Action Mailer delivery method, mail sent
with `deliver_later` on Solid Queue, and every send recorded in
`email_deliveries`. Development uses `letter_opener`-style previews via
Action Mailer previews and the `:test`/`:file` delivery method, never real
sends.

### ADR-019 Self-hosted brand fonts - Accepted (product owner, 2026-10-25)
Space Grotesk, Inter and JetBrains Mono are all SIL Open Font License fonts.
Serving `woff2` files from `app/assets/fonts/` avoids a third-party request on
every page (privacy, CSP and performance) at the cost of a few hundred KB in
the repo.

### ADR-020 Pagination with Pagy - Accepted
Rails has no built-in pagination. Pagy is small and needs only Ruby's own
`json`, `uri` and `yaml` gems. The first paginated list arrives in P3; P2 lists
are short enough to skip pagination.

Confirmed with feature 18 (Pagy 43). The lead list (`Admin::LeadsController`)
is the first user:
- Offset pagination, 25 rows a page, newest first. The controller includes
  `Pagy::Method` itself; no other controller paginates yet.
- The controller passes a sanitised `page:` (1 to 999999, anything else is
  page 1) instead of letting Pagy read the raw param.
- A page past the end raises `Pagy::RangeError` (`raise_range_error: true`)
  and redirects to the last page with the same filters.
- `components/_pagination` renders Previous, "Page N of M" and Next from the
  Pagy readers, styled with daisyUI `join`; filters carry over through
  `page_url`.

### ADR-021 Spam protection without CAPTCHA first - Accepted
Source: PRD §4.5, §21. Honeypot field, minimum time-to-submit check, Rails 8
`rate_limit` on the enquiry endpoint, and server-side validation. Add a
privacy-friendly CAPTCHA (for example Cloudflare Turnstile) only if real spam
gets through; that is an external service and needs approval.

Built in feature 16a (`Public::EnquiriesController`):
- **Honeypot:** a `website` text field, off screen and hidden from assistive
  technology.
- **Timing token:** the form's render time, signed with
  `message_verifier("enquiry_form")`. A submission less than 3 seconds after
  the render shows the form again with a message, because a quick person can
  simply send again. There is no upper age, so a tab left open still works.
  The form shown again after a validation error keeps the token it was sent
  with, so a visitor who fixes one field and sends again at once is not told
  to slow down.
- **Silent discard:** a filled honeypot, or a missing or forged token, is
  discarded silently. Nothing is saved, the visitor sees the normal thank-you
  page, and one log line names only the reason ("honeypot" or "token"), never
  the submitted values. A bot learns nothing it could adapt to.
- **Rate limit:** `rate_limit` allows 10 posts per hour per IP address.
  Further posts get the form again with status 429, the visitor's answers kept
  and a message (plus the contact email when one is set).

### ADR-029 The website enquiry form - Accepted (feature 16a; budget removed by the product owner, 2026-12-07)
Source: PRD §4.5, §6.2.
- **No budget question.** The product owner removed "Estimated budget" from
  the enquiry form on 2026-12-07. `leads.budget_range` is not created. The
  staff estimate (`budget_cents` and `currency`, feature 18) is unaffected.
- **A thank-you page.** The confirmation (PRD §4.5 step 6) is a page at
  `/contact/thanks`, reached by a redirect after the post, so reloading it
  never sends the enquiry twice. Until feature 16b sends the acknowledgement,
  it promises a reply by email but not an automatic email.
- **No phone yet.** The form asks no phone number, so the `leads.phone`
  column (PRD §6.2) is added by the first feature that writes one.
- **Searchable country (product owner, 2026-12-07).** Country stays a select
  of the 249 country names, and a small Stimulus controller
  (`searchable-select`) adds a search box at the top of the open list.
  Typing filters the names, ignoring case and accents, with matches at the
  start of a word first; Up, Down and Enter pick and Escape closes. It
  follows the ARIA combobox and listbox pattern. The native select stays in
  the form, hidden, and submits the ISO code, so the server side is unchanged
  and the plain select still works without JavaScript. A `<datalist>` text
  field was tried first and turned down: the owner wanted a select. No
  library was added.

### ADR-030 Public footer and legal pages - Accepted (product owner, 2026-12-07)
Source: PRD §4.1, OD-12.
- **Footer:** one row on ink: the copyright line, then "Terms of service",
  "Privacy" and "Cookies". The logo, description, the Services, Explore,
  Contact and Follow columns, and sign in or out were removed from it. Sign in
  (or Sign out) moved to the header bar and the mobile drawer, so every visitor
  can still reach it.
- **Legal pages:** a Cookie Policy page (`cookies`) joins privacy and terms,
  and the terms page is titled "Terms of Service". The footer always links to
  all three. A page without published wording answers 200 with its title and
  "This page is being written." (plus the contact email when set), marked
  `noindex` and left out of the sitemap. The wording itself remains the
  owner's to supply (OD-12).

### ADR-031 Proposal milestone schedules - Accepted (product owner, 2026-12-13)
Source: PRD §7, §11.1; feature 21c.
- **What is split:** a schedule splits the proposal's `total_cents`, tax
  included, so the instalments add up to the Total the client sees. Later
  milestone invoices (feature 35) start from these tax-inclusive amounts.
- **One kind per schedule:** a schedule is split either by percentage or by
  fixed amount, never a mix. A fixed-amount milestone stores no percentage
  (`percentage_bps` NULL); the split is not stored separately.
- **By percentage:** every milestone has 0.01% to 100%, and they must add up to
  exactly 100%. Each amount is its share rounded half up, except the last
  milestone in order, which takes the remainder so the amounts add up to the
  total exactly. A total too small for that (the remainder would be negative)
  is refused.
- **By fixed amount:** each amount is above zero, and they must add up to
  exactly the total, so changing the lines means updating the amounts in the
  same save.
- **When:** both sums are checked on every save of a draft, not only at issue.
- **Billing models:** the builder offers a schedule for fixed price and
  milestone billing. Saving an Hourly proposal that still has milestones is
  refused; nothing is deleted or hidden silently.

### ADR-022 Realtime through Turbo Streams over Solid Cable - Accepted
Source: PRD §2, §10.2, §16. Action Cable connections authenticate from the
session cookie. Stream names are signed (`turbo_stream_from`) and only
rendered to users who passed authorization. Staff-only content uses separate
streams from client-visible content.

### ADR-023 Background jobs and recurring work on Solid Queue - Accepted
Email, PDF generation, webhook processing, notifications and reminders run as
Active Jobs. Scheduled work (overdue marking, payment reminders, follow-up
reminders, proposal expiry, Stripe reconciliation) uses `config/recurring.yml`.

### ADR-024 Single sign-in for staff and clients, different landing areas - Accepted
One `users` table and one sign-in page. After sign-in, staff land in `/admin`
and client users in `/portal`. A user may not be both staff and a client
contact (validation and policy check). This avoids two authentication systems.

### ADR-026 CMS rich text with Action Text - Accepted (product owner, 2026-10-27)
Case studies, service descriptions, FAQs and the legal pages need headings,
lists and links, which Rails cannot render from plain text. Decision: Rails
Action Text (`has_rich_text`) with the Trix editor, so administrators edit with
a toolbar instead of Markdown. Rich text is stored as HTML in
`action_text_rich_texts` and sanitized by Action Text's allow-list on every
render, so no raw HTML column is ever output unsanitized. Restrictions:
in-text file uploads are turned off in the editor and any attachment is
refused by validation, so every image goes through the media library and its
alt-text rules; the Trix heading renders as `<h2>` so each page keeps one
`<h1>`. Trade-off accepted: one heading level inside rich text. Replaces the
earlier proposal (Commonmarker restricted Markdown), which needed a gem and
Markdown syntax.

### ADR-027 User light/dark mode across the whole site - Accepted (product owner, 2026-10-25)
Every area (public, auth, admin, portal) supports both a light and a dark
theme. Defaults follow PRD §20.3: public pages start dark, admin and
portal start light. A sun/moon toggle in the public header and the app top bar
switches theme; the choice applies site-wide and is remembered in a
long-lived cookie (`theme=light|dark`) so the server renders the right
`data-theme` with no flash. The app sidebar stays dark in both themes as a
brand anchor. Updated 2026-10-29: the public hero and footer follow the selected
theme, using light surfaces and dark text in light mode. Reference implementation:
`prototypes/theme.css`.
**Superseded 2026-12-02 (product owner):** the whole site is dark only. The
light theme, the sun/moon toggle, the `theme` cookie and the Turbo
theme sync were removed; every layout renders `techdrive-dark`. PRD §20.3 and the
project plan still describe both themes and need the owner's update.

### ADR-025 Hosting with Kamal on a Sydney-region server - Proposed (resolves PRD OD-1 partially)
The repo already contains a Kamal setup. See `deployment.md` for the
comparison with Render. Final choice is open (OD-01).

### ADR-028 Content Security Policy shape - Accepted (feature 2)
Enforced in every environment from P1. Scripts need `'self'` plus a fresh
per-request nonce (`SecureRandom.base64(16)`); importmap tags and
`csp_meta_tag` carry it, and any inline script (such as the pre-paint theme
script) must use `content_security_policy_nonce`. `style-src` is
`'self' 'unsafe-inline'` without a nonce, because `style=""` attributes cannot
carry one; script injection stays blocked. `form-action` is not set yet:
Chrome applies it to the redirect after a form post, so P6 adds it together
with the Stripe Checkout origin. Other directives: `object-src 'none'`,
`base-uri 'self'`, `frame-ancestors 'none'`, `img-src`/`font-src`
`'self' data:`, `connect-src 'self'`.

---

## 3. Working assumptions

These are reversible defaults used so planning can continue. Each is marked
where it is used.

| ID | Assumption | Revisit by |
|---|---|---|
| A-01 | One agency, a small team (fewer than 20 staff), fewer than a few hundred client users. No horizontal scaling work. | P8 |
| A-02 | Only NZD and USD are supported in v1. Adding a currency is a check-constraint and config change. | P6 |
| A-03 | Country decides the default currency only: `NZ` gives NZD, anything else gives USD. Staff can override before commercial terms are agreed. | P3 |
| A-04 | **Accepted (product owner, 2026-10-25):** staff permissions start as a role (`admin`, `staff`) plus four capability flags: `manage_leads`, `manage_content`, `view_finance`, `manage_finance`. All default to false for staff. (OD-09) | P1 |
| A-05 | Client organisation roles: `owner` (all organisation access, can invite), `collaborator` (only projects they are added to), plus independent flags `billing_contact` and `approver`. Owners have both flags implicitly. | P3 |
| A-06 | Hourly rate resolution: project membership rate, else project default rate, both in the project currency. Time entries snapshot the rate at approval. (OD-10) | P4 |
| A-07 | Time entries are approved by an administrator or the project manager before invoicing. | P4 |
| A-08 | A proposal can belong to a lead (before conversion) or to a client organisation. | P3 |
| A-09 | Tax is stored per invoice line as a rate in basis points plus a label (for example `GST 15%` would be 1500 bps). The default comes from agency settings. Nothing is inferred from currency. (OD-07) | P6 |
| A-10 | Payment reminders are sent 3 days before the due date, on the due date, and 7 days after, until paid or voided. Configurable later. | P6 |
| A-11 | Default user time zone is `Pacific/Auckland`; dates are shown in the viewer's time zone and stored in UTC. | P1 |
| A-12 | Lead and enquiry personal data is kept until an administrator archives or deletes the lead. Retention rules are an open legal question (OD-12). | P2 |

---

## 4. Open decisions

Work that needs these decisions stops at the boundary given. Nothing here may
be invented during implementation.

| ID | Decision | PRD ref | Needed by | Current boundary |
|---|---|---|---|---|
| OD-01 | Hosting provider | §27.1 | P8 (P2 if staged launch) | Build and test locally; `deployment.md` compares options. |
| OD-02 | Final agency domain | §27.2 | P2 (SEO canonical URLs) | **Resolved 2026-12-07:** techdrive.dev. It still reaches the app only through the `APP_HOST` env var; no hardcoded domain. |
| OD-03 | Production email sending domain | §27.3 | P2 (real sends) | Development and test never send real email. |
| OD-04 | File storage provider (S3, Cloudflare R2, other) | §27.4 | P4 (private files in production) | Disk service locally; storage config by env. |
| OD-05 | PDF library | §27.5 | P3 | Resolved 2026-12-14: Prawn and prawn-table (ADR-016). |
| OD-06 | Proposal acceptance workflow | §27.6 | P3 | **Resolved 2026-10-25:** signed link, click-to-accept (flow below). |
| OD-07 | GST and international tax treatment | §27.7 | P6 issue-ready invoices | Tax is configurable per line; defaults must be confirmed with an accountant before production. |
| OD-08 | Backup retention policy | §27.8 | P8 | Provider defaults in staging only. |
| OD-09 | Staff permission granularity | §27.9 | P1 | **Resolved:** A-04 accepted. |
| OD-10 | Hourly rates by staff member and project | §27.10 | P4 | Proposed: A-06. |
| OD-11 | Launch strategy: staged (public site live after P2) or all at once after P8 | new | P2 | **Resolved 2026-10-25:** all at once after P8. Hosting, domain and email domain can wait until P8. |
| OD-12 | Privacy policy, terms and data retention text (NZ Privacy Act 2020 and client jurisdictions) | §4.1 | P2 go-live | Pages exist with admin-editable content; no legal text is written by the agent. |
| OD-13 | Real portfolio entries, testimonials and the hero image (licence and source) | §4.2, §28.16 | P2 go-live | Empty states shown when no published content exists; nothing fabricated. |
| OD-14 | Agency legal details for documents (legal name, NZBN, GST number, address, bank account for transfers) | §11.3, §13 | P6 | Stored in agency settings; required before issuing a real invoice. |
| OD-15 | Error monitoring provider (Sentry, Honeybadger, AppSignal, other) | §22 | P8 | `Rails.error` reporting wired; provider plugged in later. |
| OD-16 | Bank transfer currencies: one NZD account only, or also a USD account | §12.3 | P6 | Payment instructions are per currency in settings. |
| OD-17 | Refund policy: who may refund, and whether refunds are issued only from Stripe or also recorded for bank transfers | §12.4 | P6 | Refunds via Stripe are recorded from webhooks; manual refund recording is admin-only. |
| OD-18 | Internal cost rates for project profitability (PRD §17.3 "where costs are available") | §17.3 | P7 | No cost data is modelled; the report shows billable hours and budget versus invoiced, and profitability shows "not available". |

### OD-06 acceptance workflow (accepted 2026-10-25)

1. Admin issues a proposal. It gets a number and an immutable snapshot.
2. The recipient gets an email with a link containing a signed, expiring,
   single-proposal token (`generates_token_for`, 30 days or the proposal
   expiry, whichever is sooner). Existing portal users can also open it from
   the portal.
3. Opening the link marks the proposal `viewed` (first view recorded).
4. To accept, the recipient confirms their full name and email address and
   ticks an acknowledgement of the terms. The app records name, email,
   timestamp, IP address, user agent and the snapshot digest in
   `proposal_acceptances` and `audit_logs`.
5. Rejection records the same identity data plus an optional reason.
6. Acceptance never changes the snapshot. Staff are notified and can then run
   lead conversion (if the proposal belongs to a lead) as an explicit action.

This is a click-to-accept record, not an electronic signature (PRD §7).

---

## 5. Changes to the PRD structure proposed by this plan

None of these change requirements. They need confirmation because they differ
from the literal PRD text.

| Change | Reason | Decision |
|---|---|---|
| RSpec instead of the Rails test framework (Minitest) | Product owner choice | ADR-002 (accepted) |
| Single `Admin::` namespace instead of `admin/` plus `staff/` | Same screens, different permissions | ADR-005 |
| ERB partial components instead of `app/components/` | Avoids a dependency | ADR-006 |
| Extra tables not listed in PRD §18: `document_sequences`, `proposal_milestones`, `proposal_acceptances`, `refunds`, `faqs`, `navigation_links`, `portfolio_images`, `task_comments`, `conversation_reads`, `notification_preferences`. Invitations use signed tokens (no table) and agency billing settings live in `site_settings` | Each is needed by a PRD requirement that has no table yet | `database-schema.md` |
| Phase 1 creates minimal `client_organizations` and `organization_memberships` | Needed to build and test the client portal layout and tenant isolation from day one | `project-plan.md` |
| Phase 2 creates the `leads` table | Enquiries are stored as leads (PRD §4.5) before the CRM exists | `project-plan.md` |
| Notifications table arrives in Phase 3, not as a separate phase | First in-app notification event (assigned lead) is in P3 | `project-plan.md` |
| Codex engineering rules (PRD §28) apply to every AI tool | Repo uses `AGENTS.md` for all tools | Apply when Blueprint plans are written |
