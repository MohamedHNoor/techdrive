# Architecture

System architecture for the TechDrive agency platform. Requirements come
from `PRD.md`; decisions are referenced by ID from `decisions.md`.

## 1. System context

```mermaid
flowchart LR
  visitor([Visitor]) -->|HTTPS| app
  client([Client user]) -->|HTTPS + WebSocket| app
  staff([Staff / Admin]) -->|HTTPS + WebSocket| app

  subgraph app[Rails 8.1 monolith]
    web[Puma: web requests]
    cable[Action Cable on Solid Cable]
    jobs[Solid Queue workers]
  end

  app --> pg[(PostgreSQL\nprimary + queue + cache + cable)]
  app --> storage[(Object storage\nprivate + public buckets)]
  jobs -->|send email| resend[Resend API]
  app -->|Checkout Sessions, refunds| stripe[Stripe API]
  stripe -->|signed webhooks| app
  resend -.->|delivery webhooks, later| app
```

One deployable Rails application serves the public site, the internal
dashboard, the client portal, webhooks and WebSockets. Background work runs in
Solid Queue, either inside Puma (small deployments) or as a separate `bin/jobs`
process. There is no separate frontend application (ADR-001).

## 2. Application areas

| Area | Namespace | Mount | Layout | Theme | Who |
|---|---|---|---|---|---|
| Public website | `Public::` | `/` | `public` | `techdrive-dark` | Everyone |
| Authentication | top level (`SessionsController`, `PasswordsController`, `InvitationsController`, `Mfa::`) | `/login`, `/logout`, `/forgot-password`, `/reset-password/:token`, `/invitations`, `/mfa` | `auth` | `techdrive-dark` | Everyone |
| Internal dashboard | `Admin::` | `/admin` | `admin` | `techdrive-dark` | Administrators and staff (ADR-005) |
| Client portal | `Client::` | `/portal` | `portal` | `techdrive-dark`, light `techdrive-portal` body | Client users |
| Webhooks | `Webhooks::` | `/webhooks/stripe` (later `/webhooks/resend`) | none | none | Stripe, Resend |
| Health | Rails | `/up` | none | none | Load balancer |

Each namespace has a base controller that sets the layout and enforces its
gate:

- `Public::BaseController` allows unauthenticated access.
- `Admin::BaseController` requires a signed-in user with an active staff
  membership and enforces `verify_authorized` / `verify_policy_scoped`.
- The emailed MFA code for administrators (ADR-010) is enforced one level up,
  in the `Authentication` concern (`require_mfa_verification`), so every
  authenticated controller is covered, not only `/admin`. An unverified
  administrator session reaches only `/mfa/challenge`, `/mfa/code` and sign-out.
- `Client::BaseController` requires a signed-in user with at least one active
  organisation membership and enforces the same Pundit checks.
- `Webhooks::BaseController` skips CSRF and session authentication and
  verifies the provider signature instead.

## 3. Code organisation

```text
app/
  controllers/
    concerns/authentication.rb         # from the Rails generator
    concerns/authorization.rb          # Pundit wiring, error handling
    public/                            # pages, services, portfolio, enquiries
    admin/                             # dashboard, leads, clients, projects, invoices, settings...
    client/                            # portal dashboard, projects, messages, invoices...
    webhooks/                          # stripe
    sessions_controller.rb, passwords_controller.rb, invitations_controller.rb
    mfa/                               # emailed code challenge and resend
  models/                              # Active Record models and small value objects
  policies/                            # Pundit policies, one per model, plus headless policies
  services/
    crm/                               # LeadConversion, ProposalIssuance, ProposalAcceptance, ProposalRevision
    projects/                          # MilestoneApproval, ChangeRequestApproval, TimeEntryApproval
    billing/                           # InvoiceBuilder, InvoiceIssuance, PaymentRecorder,
                                       # StripeCheckout, StripeEventProcessor, ReceiptIssuance,
                                       # CreditNoteIssuance, InvoiceRecalculation
    notifications/                     # Notifier (in-app + email fan-out)
  jobs/                                # deliveries, PDFs, webhooks, reminders, reconciliation
  mailers/                             # one mailer per domain, all inherit ApplicationMailer
  pdfs/                                # Prawn document classes (ADR-016)
  views/
    layouts/                           # public, auth, admin, portal, mailer
    components/                        # reusable ERB partials (ADR-006)
    public/ admin/ client/ shared/
  javascript/controllers/              # Stimulus controllers
  assets/tailwind/application.css      # Tailwind v4 CSS-first config + daisyUI themes
  assets/fonts/                        # self-hosted woff2 (ADR-019)
config/recurring.yml                   # scheduled jobs (ADR-023)
docs/                                  # this documentation
spec/                                  # RSpec (ADR-002)
```

Rules:

- Controllers stay thin: load records through policy scopes, authorize, call a
  model method or service, render or redirect.
- Models own validations, associations, scopes, enums and single-record
  transitions.
- Services own workflows that touch several records or external APIs, run in a
  transaction, write the audit log, and return a result object
  (`Data.define(:success?, :record, :errors)`), ADR-007.
- Views never query the database beyond what the controller loaded; use
  `includes` / `preload` in controllers to avoid N+1 queries.
- Jobs are thin wrappers around services and are safe to retry (idempotent).

## 4. Request lifecycle

```mermaid
sequenceDiagram
  participant B as Browser
  participant C as Admin/Client controller
  participant A as Authentication concern
  participant P as Pundit policy
  participant S as Service / model
  participant DB as PostgreSQL

  B->>C: GET /portal/projects/:id
  C->>A: resume session from signed cookie
  A-->>C: Current.user, Current.session
  C->>P: policy_scope(Project).find(id)
  P-->>C: scoped relation (organisation memberships)
  C->>P: authorize project, :show?
  C->>S: load milestones, messages (preloaded)
  S->>DB: queries
  C-->>B: HTML (Turbo Drive) or Turbo Stream
```

Records are always found through a scope that already encodes access (for
example `policy_scope(Project).find(params[:id])`), so a guessed UUID from
another organisation raises `ActiveRecord::RecordNotFound` (404) before
authorization runs. `authorize` then checks the specific action.

## 5. Domain model overview

```mermaid
flowchart TB
  subgraph Identity
    User --- Session
    User --- StaffMembership
    User --- OrganizationMembership
  end
  subgraph CRM
    Lead --- LeadActivity
    Lead --- FollowUp
    Proposal --- ProposalItem
    Proposal --- ProposalMilestone
    Proposal --- ProposalAcceptance
  end
  subgraph Delivery
    ClientOrganization --- Project
    Project --- ProjectPhase --- Milestone --- Task
    Project --- ProjectMembership
    Project --- TimeEntry
    Project --- ChangeRequest
    Project --- Conversation --- Message
    Project --- ProjectFile
  end
  subgraph Billing
    Invoice --- InvoiceItem
    Payment --- PaymentAllocation --- Invoice
    Payment --- Receipt
    Payment --- Refund
    Invoice --- CreditNote
    StripeWebhookEvent
  end
  subgraph CMS
    Service
    PortfolioProject
    Testimonial
    Page --- PageSection
    Faq
    SiteSetting
  end
  OrganizationMembership --- ClientOrganization
  Lead -->|converts to| ClientOrganization
  Proposal --> ClientOrganization
  Invoice --> ClientOrganization
  Invoice --> Project
  TimeEntry -->|invoiced as| InvoiceItem
  Milestone -->|billed as| InvoiceItem
```

Full columns, constraints and indexes are in `database-schema.md`.

## 6. Key workflows

### 6.1 Enquiry to lead (P2)

1. `Public::EnquiriesController#create` is rate limited (`rate_limit to: 5,
   within: 10.minutes`) and rejects the honeypot and too-fast submissions.
2. A `Lead` is saved with `source: "website"`, `stage: "new"` and the consent
   timestamp. This happens before any email is attempted.
3. After commit, `EnquiryMailer.acknowledgement` and
   `EnquiryMailer.new_lead_notification` are enqueued with `deliver_later`.
4. Each send creates an `email_deliveries` row. Failures retry with backoff and
   end as `failed` rows visible in the admin, so the stored lead is never lost
   (PRD §4.5).

### 6.2 Lead conversion (P3)

`Crm::LeadConversion.new(lead, attributes).call(by:)` (23), from
`Admin::Leads::ConversionsController` (`/admin/leads/:id/conversion`, lead
managers only). The form starts from the lead: a new organisation named after
its company (or contact) in its country, and its contact as an owner.

1. In one transaction, `lead.lock!` re-reads the lead. A lead already converted
   (a duplicate click or a second tab) returns `:already_converted`; one that
   isn't a current Won lead returns `:not_convertible`. Both go back to the
   lead's page, changing nothing.
2. Create the `ClientOrganization` (default currency from its country, A-03),
   or link an existing one that isn't archived, re-checked under a share lock
   (`FOR SHARE`): an archive waits for it, but adding a contact's foreign keys
   don't, so a Contacts-tab invite of the same person can't deadlock with it.
3. Add the contact through `Clients::Invite#save_without_sending`, the
   Contacts tab's checks and records. It locks an existing account's user row
   before its checks, so two requests adding the same person take turns and the
   second gets the existing-contact error. An active contact of that organisation
   is linked as they are. Any error rolls the whole conversion back and shows
   the form again.
4. Set `converted_at`, `converted_by_id` and `client_organization_id`; write a
   `conversion` activity and the `lead.converted` audit entry. The stage stays
   Won: `Lead#change_stage`, the stage controller and Mark as lost refuse a
   converted lead.
5. After the commit, the invitation or access email is enqueued, so a rolled
   back conversion sends nothing.
6. Several leads may link to one organisation, so there is no unique index on
   `leads.client_organization_id`. Duplicate conversion is prevented by the row
   lock plus the `converted_at` check, and the `leads_converted_check`
   constraint requires a Won stage, `client_organization_id` and
   `converted_by_id` whenever `converted_at` is set.

Feature 24 extends the same service: create or link the `Project` (status
`draft`), copy the accepted proposal's billing terms if one exists, and set
`leads.project_id`.

### 6.3 Proposal issue and acceptance (P3)

See OD-06 in `decisions.md`. `Crm::ProposalIssuance` (22a) locks the draft,
then its lead and client, and checks the issuing rules: an expiry date of
today or later, at least one line item, and a lead or client that isn't
archived. In one transaction it
takes the next `PRO-` number from `Documents::NumberAllocator`, sets
`issued_at` and status `sent`, stores the snapshot and its SHA-256 digest,
and writes the `proposal.issued` audit entry. For a lead's proposal it also
adds a `proposal` timeline entry, and a lead at New, Contacted or Qualified
moves to Proposal sent; a lead at a later stage keeps its stage. After the
commit it enqueues `GenerateDocumentPdfJob`, which stores the PDF and then
emails it to the recipient. From then on the proposal, its lines and its
milestones are read-only. `Crm::ProposalAcceptance` (22c) takes the
recipient's accept or reject from the review page. It locks the proposal,
checks status `sent`/`viewed` and expiry, and checks that the form's digest is
the issued terms' and that the stored snapshot still hashes to it. It then
records the one `proposal_acceptances` row, sets `accepted` or `rejected` with
its time, and writes the audit entry. After the commit it emails the agency
inbox (`ProposalMailer.accepted` or `.rejected`). It changes no lead stage:
conversion stays an explicit staff action (OD-06 step 6, feature 23).

Feature 22d closes the loop. `ProposalExpiryJob` runs daily at 00:15
Pacific/Auckland and expires each `sent` or `viewed` proposal whose expiry
date has passed (a proposal is open through its whole expiry date). It locks
each one and checks the rule again, then sets `expired` with `expired_at` and
writes `proposal.expired` from `system`. `Crm::ProposalRevision` changes an
issued proposal the only way its frozen terms allow: under the original's
lock it copies a `sent`, `viewed`, `rejected` or `expired` proposal (never an
accepted one) into a new draft linked by `revision_of_id`, at most once
(unique index), and writes `proposal.revised`. Issuing that draft locks the
revision, then its original, then the lead and client. It is refused once the
original was accepted; otherwise an original still `sent` or `viewed` moves to
`expired` in the same transaction, so its review link stops working and the
recipient has one live link.

### 6.4 Milestone approval (P5)

Staff submit a milestone (`submitted`). A client user with the `approver`
flag (or owner) approves or requests changes through
`Projects::MilestoneApproval`, which locks the milestone, verifies it is still
`submitted`, writes a `milestone_approvals` row (actor, decision, comment,
timestamp) and moves the milestone to `approved` or `changes_requested`. If
the milestone is billable, an administrator is notified that it is ready to
invoice (invoicing is never automatic without admin action in v1).

### 6.5 Invoice issuance (P6)

`Billing::InvoiceIssuance.call(invoice:, actor:)`

1. Lock the invoice; require `draft`, at least one item, currency present.
2. For hourly lines, lock the referenced `time_entries` (`FOR UPDATE`) and
   verify none is already linked to another non-void invoice item.
3. Recalculate subtotal, tax and total from items in integer cents.
4. Assign the number from `document_sequences` (ADR-014).
5. Write the snapshot, set `issued_at`, `status = issued`.
6. After commit: enqueue PDF generation, then the invoice email.

### 6.6 Stripe payment (P6)

```mermaid
sequenceDiagram
  participant Cl as Client
  participant R as Rails
  participant S as Stripe
  participant J as StripeEventJob
  Cl->>R: POST /portal/invoices/:id/checkout
  R->>R: authorize billing access, lock invoice, check payable + outstanding > 0
  R->>S: create Checkout Session (currency, amount = outstanding, metadata invoice_id)
  R-->>Cl: 303 redirect to Stripe
  Cl->>S: pays
  S->>R: POST /webhooks/stripe (signed)
  R->>R: verify signature, INSERT stripe_webhook_events (unique event id)
  R-->>S: 200 (duplicate event also returns 200)
  R->>J: enqueue process(event_id)
  J->>J: lock event row, skip if processed
  J->>J: lock invoice, create payment (unique provider ref), allocate min(amount, outstanding)
  J->>J: excess -> unallocated payment, alert admin
  J->>J: recalc invoice status, issue receipt, mark event processed
  J-->>Cl: receipt email (after commit)
```

The success redirect only shows "We are confirming your payment" and polls the
invoice status with a Turbo Frame; it never records a payment (PRD §12.2).

### 6.7 Bank transfer (P6)

An administrator with `manage_finance` records amount, date, reference and
currency through `Billing::PaymentRecorder`. The same recorder is used for
Stripe payments, so allocation, over-allocation checks, receipts and audit
logging are identical. A unique index on `(method, provider_reference)`
prevents recording the same transfer twice. Client-uploaded proof of payment
is just a file attached to the invoice and never changes payment state.

## 7. Cross-cutting concerns

### 7.1 Transactions and locking

- Every financial state change runs inside one transaction with the invoice
  row locked (`invoice.lock!`) before reading balances.
- Lock order is always: `stripe_webhook_events` -> `invoices` (ordered by id
  when several) -> `payments` -> `time_entries`, to avoid deadlocks.
- Derived columns (`amount_paid_cents`, `credited_cents`) are recalculated from
  allocations and credit notes inside the same transaction, never incremented
  blindly.
- Database check constraints back up the application checks (see
  `database-schema.md` §9).

### 7.2 Idempotency

| Operation | Idempotency key |
|---|---|
| Stripe webhook | `stripe_webhook_events.stripe_event_id` unique |
| Stripe payment | `payments (method, provider_reference)` unique, using the PaymentIntent ID |
| Stripe refund | `refunds.stripe_refund_id` unique |
| Bank transfer | `payments (method, provider_reference)` unique |
| Receipt | `receipts.payment_id` unique |
| Invoice of a time entry | `time_entries.invoice_item_id` single FK plus lock |
| Lead conversion | lead row lock plus `converted_at` |
| Email delivery | `email_deliveries` row created before the job; the job skips rows already `sent` |
| Checkout Session | reuse the open session stored on the invoice when not expired; expire it before creating a new one |

### 7.3 Realtime

Turbo Streams broadcast after commit from models or services
(`broadcast_append_later_to`). Stream identifiers:

| Stream | Subscribers |
|---|---|
| `[conversation]` | participants allowed to read that conversation; internal conversations are staff-only by construction |
| `[user, :notifications]` | that user only |
| `[invoice, :status]` | users allowed to view that invoice (payment confirmation page) |
| `[project, :activity]` | staff on the project; a separate `[project, :client_activity]` stream carries client-visible events |

`ApplicationCable::Connection` identifies `current_user` from the signed
session cookie and rejects unauthenticated connections.

### 7.4 Configuration and secrets

- Secrets come from environment variables injected by the host (Kamal secrets
  or the platform's secret store) and are read in initializers. Rails encrypted
  credentials hold only the Active Record Encryption keys and the
  `secret_key_base` via `RAILS_MASTER_KEY`.
- Required variables: `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`,
  `RESEND_API_KEY`, `APP_HOST`, `MAIL_FROM`, `ADMIN_NOTIFICATION_EMAIL`,
  storage credentials, `DATABASE_URL` variants. See `deployment.md`.
- Development and test use Stripe test keys only (`sk_test_...`), and the app
  refuses to boot in production with a test key, or in development with a live
  key.

### 7.5 Observability

- Request logs tagged with `request_id`; JSON log format in production.
- `Rails.error.report` used for handled exceptions; an error monitoring
  provider subscribes later (OD-15).
- Solid Queue failed jobs visible to administrators through Mission Control
  Jobs, mounted under `/admin/jobs` behind the administrator policy
  (P8, optional dependency).
- `stripe_webhook_events` and `email_deliveries` have admin list pages showing
  status and errors.

### 7.6 Time zones and dates

Times are stored in UTC. `Current.user.time_zone` (default
`Pacific/Auckland`, A-11) is applied with `Time.use_zone` around requests.
Due dates and issue dates are `date` columns evaluated in the agency time zone
(`site_settings.time_zone`) for overdue calculations.

## 8. Risk register

### 8.1 Security risks

| Risk | Mitigation | Phase |
|---|---|---|
| Missing authorization on a new action | `verify_authorized` / `verify_policy_scoped` after actions in base controllers; policy tests; authorization request tests for every client-facing route | P1 onward |
| Mass assignment of `role`, `organization_id`, `status`, amounts | Strong params never permit role, ownership or financial fields from client-facing forms; status changes go through transition methods | All |
| Account takeover of an administrator | Emailed MFA code required (ADR-010; administrator mailboxes must have their own strong MFA because mailbox access defeats this factor), sign-in rate limiting (generator default), code attempt limits, session revocation on password change, admin session list | P1 |
| Session theft | `secure`, `httponly`, `same_site: :lax` cookies; `force_ssl` in production; sessions expire after 14 days of inactivity (12 hours for admins) and 30 days after sign-in | P1 |
| Invitation or proposal token leakage | Purpose-scoped `generates_token_for` tokens that expire and are invalidated by state changes (token embeds `accepted_at`/`status`) | P3 |
| Private files exposed through permanent Active Storage URLs | ADR-017: authorized download controllers and short-lived URLs; no `rails_blob_path` for private files | P4 |
| Stored XSS in CMS, messages, proposals | Plain text with `simple_format`, or Action Text rich text sanitized by its allow-list on render with attachments refused (ADR-026); no raw HTML fields (PRD §15) | P2 |
| CSV formula injection in exports | Prefix cells beginning with `=`, `+`, `-`, `@` with a single quote | P7 |
| Webhook spoofing | Signature verification with `Stripe::Webhook.construct_event` on the raw body; reject on failure with 400 | P6 |
| Email enumeration on password reset and invitations | Generic responses (generator default) | P1 |
| Open redirect after sign-in | Only redirect to stored internal paths (`url_from`) | P1 |
| Upload abuse (malware, huge files, HTML/SVG served inline) | Content-type and size validation, `Content-Disposition: attachment` for non-image types, SVG uploads disallowed for clients | P4 |
| Content Security Policy gaps | Enable CSP with nonces for importmap scripts; Stripe is reached by redirect so no Stripe.js is needed | P1 |
| Dependency vulnerabilities | Existing Brakeman, bundler-audit and importmap audit in CI; Dependabot already configured | P1 |

### 8.2 Financial consistency risks

| Risk | Mitigation |
|---|---|
| Mixed-currency arithmetic | Currency column on every amount; `PaymentRecorder` refuses to allocate unless `payment.currency = invoice.currency`, and `payment_allocations` stores the currency with a composite FK check against both parents (see `database-schema.md` §9); reports group by currency |
| Rounding drift in tax and percentage milestones | Integer cents; tax computed per line with round-half-up; milestone percentages computed so the last instalment takes the remainder and the sum equals the agreed total exactly |
| Editing issued documents | Snapshots (ADR-013); once issued, the model rejects changes to commercial columns and items (only status and derived paid/credited columns may change), and admin forms for issued documents do not exist |
| Over-allocation | Lock invoice; allocate `min(amount, outstanding)`; check constraint `amount_paid_cents + credited_cents <= total_cents`; check `allocated_cents <= amount_cents` on payments |
| Duplicate payment recording | Unique `(method, provider_reference)`; unique Stripe event ID; idempotent job |
| Duplicate invoicing of time | `time_entries.invoice_item_id` plus row lock; voiding an invoice releases its entries in the same transaction |
| Duplicate invoicing of milestones | `invoice_items.milestone_id` unique where the invoice is not void (partial unique index) |
| Hard deletion of financial records | No `destroy` routes for issued documents; `restrict_with_error` associations; FKs without cascade |
| Stripe and app disagree | Daily reconciliation job compares succeeded PaymentIntents and refunds in Stripe with `payments` and `refunds`, and flags mismatches |
| Refund after invoice is paid | Refund webhook creates a `refunds` row, reduces the payment's net amount, reopens the invoice as `partially_paid` or `issued`, and notifies admins; receipts are not changed, a refund confirmation is sent instead |
| Accepted proposal terms changed later | Projects copy terms from the proposal snapshot; changes go through approved change requests |

### 8.3 Race conditions

| Scenario | Outcome without care | Mitigation |
|---|---|---|
| Client opens two tabs and pays twice | Invoice overpaid | Reuse or expire previous Checkout Session; webhook allocation caps at outstanding; excess becomes an unallocated payment flagged for refund (ADR-015) |
| Stripe sends the same event twice, or concurrently | Duplicate payment | Unique event ID insert; job locks the event row and checks `processed_at` |
| Bank transfer recorded while a Stripe webhook is processing | Over-allocation | Both go through `PaymentRecorder` which locks the invoice first |
| Two admins issue the same draft invoice | Two numbers | Invoice row lock and `draft` check inside the transaction |
| Two invoices drafted from the same time entries | Double billing | Entries locked at issue time; link uniqueness checked under lock |
| Lead converted twice (double click, two staff) | Two organisations or projects | Lead row lock and `converted_at` check |
| Proposal accepted while admin edits or it expires | Accepting stale terms | Accept only `sent`/`viewed` and unexpired, locked; issued proposals are not editable (new revision instead) |
| Milestone approved by two client users at once | Two approvals | Milestone row lock; transition only from `submitted` |
| Overdue job runs while a payment lands | Paid invoice marked overdue | Job updates with a guarded `UPDATE ... WHERE status IN ('issued','partially_paid') AND due_date < today` and recalculation after payment always wins |
| Timer started twice | Two running timers | Partial unique index: one running time entry per user |

### 8.4 Cross-organisation authorization risks

| Risk | Mitigation |
|---|---|
| Guessing another organisation's UUID in a portal URL | All portal lookups through `policy_scope` built from the user's memberships; 404 on miss |
| Nested resource mismatch (`/portal/projects/A/files/B` where B belongs to project C) | Load child through the parent association (`@project.project_files.find`) |
| IDs in form params (for example `project_id` on a change request) | Never trust form IDs; set parents from the URL-scoped record |
| Turbo Stream or Action Cable leaks | Signed stream names rendered only after authorization; separate internal and client streams; staff-only conversations never broadcast to client streams |
| Notifications or emails sent to the wrong organisation | Recipients computed from memberships at send time, not stored lists |
| Search and autocomplete endpoints | Same policy scopes; JSON responses limited to permitted fields |
| Staff seeing projects they are not assigned to | Staff scope = projects with a `project_memberships` row unless administrator |
| A user in two organisations sees mixed data | Portal dashboard groups by organisation; every query scoped by membership, not by a session-selected organisation alone |
| Report and export queries | Admin-only policies; client-facing reports are not in v1 scope |
| Internal notes and staff-only messages | Separate conversation kind `internal` and file visibility `internal`, excluded by client scopes and tested |

## 9. Performance approach

- Index every foreign key and every column used for filtering (stage, status,
  due dates, assignees).
- Preload associations in controllers; enable `strict_loading` by default in
  development and test for admin and portal controllers to catch N+1 queries.
- Pagination from P3 (ADR-020).
- Fragment caching only where measured (public pages are good candidates; Solid
  Cache is available).
- Image variants for CMS and portfolio images generated through Active Storage
  with `image_processing` (already in Gemfile), served with long cache headers.

## 10. Accessibility approach

Target WCAG 2.2 AA (PRD §22). Semantic HTML first, daisyUI components checked
for contrast with the brand colours (see `design-system.md` §3), visible focus
states, keyboard-operable menus, modals using `<dialog>`, form errors linked
with `aria-describedby`, and a keyboard alternative for the Kanban drag and
drop (a stage select on each card).
