# Project Plan

> Owner-approved condensation of `docs/PRD.md` (v1.0) and the planning set in
> `docs/`. The PRD stays the requirements baseline; `docs/` holds the detailed
> architecture, schema, authorization, design system, integrations, testing,
> deployment and decision log. When this file and `docs/` disagree, update both.

## 1. Problem - What problem are we solving?

Nodeva Digital is a new web development and software engineering agency
serving New Zealand and international clients. Running an agency normally
means juggling a marketing site, a CRM, proposals, project tools, client
email threads, invoicing and payment tracking in separate products, with
manual copying between them and no single view of the business.

This platform replaces that with one Rails application covering the whole
agency lifecycle:

Visitor -> Enquiry -> Lead -> Proposal -> Client -> Project -> Milestones ->
Invoice -> Payment -> Receipt -> Project completion

Objectives (PRD §1.1): attract and convert prospects, centralise operations,
manage staff, clients and projects, give clients transparent collaboration,
support fixed-price, hourly and milestone billing, collect payments through
Stripe and verified bank transfers, issue invoices and receipts, reduce
manual admin, and report on the business.

Brand: working name Nodeva Digital, tagline "Digital products. Built to
perform." Name and domain are subject to availability and trademark checks.

## 2. Users - Who is this for?

One agency (not multi-agency SaaS), with three kinds of signed-in users plus
public visitors:

- **Visitors**: prospective clients reading about the agency's services and
  submitting a project enquiry.
- **Administrators**: run the agency. Full access: staff and permissions,
  clients, CRM, proposals, projects, invoicing, payments, content, settings,
  reports, audit log.
- **Staff**: deliver work. See only projects they are assigned to and leads
  assigned to them. Four permission flags, all **off** by default, extend
  access: manage leads, manage content, view finance, manage finance
  (decision A-04).
- **Client users**: belong to one or more client organisations. Roles:
  `owner` (everything in the organisation, can invite colleagues) or
  `collaborator` (only projects they are added to), plus independent
  `billing contact` and `approver` flags.

Primary workflows:
- Visitor submits an enquiry; it becomes a lead and both sides get emails.
- Staff move leads through the pipeline, send a proposal; the recipient
  accepts by signed link; the lead converts into a client and project.
- Staff deliver through phases, milestones, tasks and time tracking; clients
  follow progress, message the team, approve milestones and request changes.
- Admins invoice (fixed, milestone or hourly); clients pay by Stripe or bank
  transfer; receipts go out automatically.

## 3. Features - What does the MVP need?

Version 1.0 is the whole PRD, launched at once after the production
readiness phase (decision OD-11). Built in eight phases (PRD §24):

1. **Foundation**: RSpec and CI, UUID keys, invitation-only authentication,
   administrator MFA by emailed code, staff roles and flags, Pundit default
   deny, public/admin/portal areas, brand themes, layouts and components,
   audit log.
2. **Public website and CMS**: a fixed home page, a contact page with the
   enquiry form, and privacy and terms pages. Content data (site settings,
   services, navigation, pages) changes through the content script and
   migrations, with no admin content screens (owner decision, 2026-12-05).
   SEO tags and a sitemap. The enquiry form is stored as a lead, with
   acknowledgement and admin notification emails. Portfolio, case studies,
   testimonials and FAQs were dropped on 2026-12-07 until real content exists.
3. **CRM and proposals**: lead pipeline (Kanban), assignment, follow-ups,
   activity timeline, client organisations and invitations, numbered
   proposals with line items, milestone schedules and PDFs, signed-link
   acceptance, lead conversion, in-app notifications.
4. **Project management**: projects, phases, milestones, tasks, staff
   assignment, time tracking with approval and rate snapshots, private
   versioned project files.
5. **Client portal**: dashboard, project visibility, real-time conversations
   (client and internal staff-only), milestone approvals, change requests
   with quoted approval, file sharing, organisation member management.
6. **Billing and payments**: invoices for all three billing models, issue with
   immutable snapshots and PDFs, voids and credit notes, bank transfers,
   Stripe Checkout confirmed only by idempotent webhooks, receipts, refunds,
   overdue reminders, reconciliation.
7. **Reports and operations**: financial, CRM and project reports with CSV,
   full admin dashboard, consolidated settings, audit log viewer.
8. **Production readiness**: security, accessibility and performance reviews,
   staging and production, monitoring, backups with a restore drill, runbooks,
   launch.

### Key business rules

- **Currency**: NZD for NZ clients, USD for everyone else by default
  (assumption A-03); overridable before commercial terms are agreed. Every
  proposal, project, invoice and payment has an explicit currency. NZD and
  USD are never added together; totals are shown per currency. No
  automatic conversion.
- **Money**: integer cents only. Tax per invoice line as basis points plus a
  label; never inferred from currency. GST and international treatment must
  be confirmed by an accountant before launch (OD-07).
- **Issued documents are immutable**: accepted proposals, issued invoices,
  receipts and credit notes store a snapshot; corrections happen by voiding
  or credit notes. No hard deletion of financial records.
- **Payments**: Stripe payments are recorded only from verified webhooks,
  exactly once; browser success redirects never confirm payment. Stripe pays
  the full outstanding balance of one invoice; partial payments come from
  bank transfers. Overpayments are held as unallocated and flagged, never
  dropped. Client-uploaded payment proof never marks an invoice paid.
- **Billing claims**: a time entry or milestone can be on at most one live
  invoice; voiding releases it.
- **Proposal acceptance (OD-06, decided)**: emailed signed, expiring link;
  recipient confirms name and email and ticks the terms; the app records
  time, IP, browser and the exact terms digest. Click-to-accept, not an
  electronic signature.
- **Approvals**: milestone and change-request decisions record the acting
  user and time; changes to agreed commercial terms need explicit client
  approval before they apply.
- **Content honesty**: no invented client counts, metrics, portfolio entries
  or testimonials. Testimonials cannot be published without recorded client
  permission. Empty sections are hidden rather than filled with placeholder
  claims.
- **Files are private by default**, served only through authorized
  short-lived links.

### Explicit non-goals for v1 (PRD §26)

Multi-agency SaaS tenancy, recurring subscriptions, AI-generated proposals or
AI agents, native mobile apps, payroll, full accounting, automatic bank
reconciliation, client-to-client messaging, inbound email-to-CRM, automatic
currency conversion, marketplace features, electronic signatures.

## 4. Data - What are we storing?

PostgreSQL, UUID primary keys, foreign keys everywhere, check constraints for
enums and financial invariants. Full column-level schema, ERD and migration
order: `docs/database-schema.md`.

- **Identity**: users, sessions (with emailed MFA code state), staff
  memberships, client organisations, organisation memberships, project
  memberships.
- **CRM**: leads (enquiries become leads), lead activities, follow-ups,
  proposals, proposal items, proposal milestones, proposal acceptances,
  document number sequences.
- **Projects**: projects, phases, milestones, tasks, task comments, time
  entries, project files (versioned), change requests, change request
  approvals, milestone approvals.
- **Collaboration**: conversations (client or internal), messages, read
  status, notifications, notification preferences.
- **Billing**: invoices, invoice items, payments, payment allocations,
  receipts, credit notes, refunds, Stripe webhook events.
- **CMS**: site settings (also agency legal and billing settings), pages,
  page sections, navigation links, media assets, services, FAQs (stored but
  not shown).
- **Operations**: email deliveries (every send logged), audit logs
  (security, permission, commercial, financial and content events).

Personal data: enquiry and client contact details, IP address and user agent
on enquiries and acceptances. Retention rules are open (OD-12).

## 5. Tech - What stack are we using?

- Ruby 3.4.4, Rails 8.1 monolith, PostgreSQL, ERB views.
- Hotwire (Turbo Drive, Frames, Streams), Stimulus, importmap, Propshaft.
- Tailwind CSS v4 (CSS-first) with daisyUI 5 custom themes.
- Solid Queue (jobs and recurring jobs), Solid Cable (Action Cable), Solid
  Cache.
- Authentication: Rails generator; no public sign-up; staff created by
  admins, clients by invitation; administrators verify every new session
  with an emailed 6-digit code (ADR-010; admin mailboxes must have their own
  strong MFA).
- Authorization: Pundit, default deny, every action authorized, records
  loaded through scopes; one `Admin::` area for administrators and staff
  (ADR-005), `Client::` portal at `/portal`, `Public::` site at `/`.
- Email: Action Mailer with Resend, all sends queued and logged.
- Payments: Stripe Checkout and webhooks (no Stripe.js on our pages).
- Files: Active Storage; private and public buckets.
- PDFs: Prawn proposed (OD-05).
- UI components: ERB partials with strict locals (ADR-006).
- Testing: RSpec, FactoryBot, Capybara system specs, WebMock (ADR-002).
- CI: GitHub Actions (existing scans plus a spec job).
- Proposed extra gems, each with a reason in `docs/integrations.md`:
  pundit, pagy (ADR-020), prawn, stripe, resend,
  aws-sdk-s3, mission_control-jobs (optional).

Architecture, workflows and risk register: `docs/architecture.md`.

## 6. Monetize - How will this make money?

The platform is the agency's own operating system, not a product sold to
others. It earns indirectly: winning client work through the public site and
CRM, and collecting project fees (fixed-price, milestone and hourly) through
invoices paid by Stripe or bank transfer. There is no subscription or SaaS
revenue in v1.

## 7. UI/UX - How should this look and feel?

Professional, technical, trustworthy. Full detail: `docs/design-system.md`.

- Palette: Midnight #0B1220, Navy #162338, Teal #14B8A6, Sky Blue #38BDF8,
  Mint #5EEAD4, Indigo #6366F1, Slate #334155, Light Grey #E2E8F0, Cloud White
  #F8FAFC.
- Themes: every area supports light and dark mode with a sun/moon toggle that
  applies site-wide and is remembered (ADR-027). Defaults: `nodeva-dark` for
  the public site, `nodeva-light` for admin, portal and sign-in. The app
  sidebar and public footer stay dark in both modes. White text on brand Teal fails contrast (2.49:1), so teal
  buttons use Midnight text and the light theme uses darker teal, sky and
  indigo siblings. Every theme colour pair passes WCAG AA.
- Fonts (self-hosted): Space Grotesk headings, Inter body, JetBrains Mono for
  amounts, codes and technical accents.
- Homepage hero: Midnight background, teal and blue accents, left-aligned
  headline "Digital products that drive real business growth." with "Start a
  Project" and "View Our Work"; laptop image separate from the HTML text, no
  text baked into images. Hero image to be supplied (OD-13).
- Admin and portal: sidebar drawer that collapses on mobile; tables become
  stacked cards on small screens.
- Amounts always show the currency code (NZD 1,250.00), never a bare $.
- Accessibility target WCAG 2.2 AA: keyboard operable, visible focus, labelled
  forms, accessible modals, keyboard alternative to Kanban drag and drop.

## 8. Deployment - Where and how will this ship?

Launch all at once after Phase 8 (OD-11). Details: `docs/deployment.md`.

- Shape: one Rails container (Puma + Thruster) with Solid Queue in Puma or a
  separate jobs process; PostgreSQL with primary, queue, cache and cable
  databases; private and public object storage; Resend; Stripe webhook at
  `/webhooks/stripe`; health check `/up`.
- Host: TODO (OD-01). Proposed: Kamal (already in the repo) on a
  Sydney-region server with managed PostgreSQL; Render is the simpler
  alternative.
- Environments: development, test, staging from Phase 5 (fake data, Stripe
  test mode), production.
- Env vars: `APP_HOST`, `MAIL_FROM`, `ADMIN_NOTIFICATION_EMAIL`,
  `RESEND_API_KEY`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, storage
  credentials, `RAILS_MASTER_KEY`, optional `SOLID_QUEUE_IN_PUMA`.
- Recurring jobs: session cleanup, follow-up reminders, proposal expiry,
  overdue invoices, payment reminders, Stripe reconciliation.
- Domain, email domain (SPF, DKIM, DMARC) and storage provider: TODO (OD-02,
  OD-03, OD-04).
- Backups with point-in-time recovery and a restore drill before launch;
  retention TODO (OD-08).

## 9. Usage model and constraints

- Scale: one agency, small team (under 20 staff), up to a few hundred client
  users (assumption A-01). No horizontal-scaling work.
- Internet-facing. Visitors and client users are untrusted; strict
  organisation isolation is required so clients never see another
  organisation's data. Staff see only assigned work unless granted flags.
- Single tenant (one agency); client organisations are isolated within it.
- Security requirements (PRD §21): admin MFA, rate limiting, enquiry spam
  protection (honeypot, timing, rate limit; no CAPTCHA unless spam appears),
  secure file access, webhook signature verification, idempotent payments,
  audit logging, secrets in env vars, dependency checks, backups.
- Financial integrity: transactions and row locks for every money change,
  database constraints against over-payment and cross-currency allocation.
- Accessibility: WCAG 2.2 AA.
- Non-requirements: multi-tenancy, SaaS billing, high availability beyond a
  single server, formal compliance certification.

## 10. Open decisions (TODO)

None of these may be invented; each blocks only the build item that needs it.
Full list with boundaries: `docs/decisions.md`.

| ID | Decision | Needed by |
|---|---|---|
| OD-01 | Hosting provider | Phase 8 |
| OD-02 | Final agency domain | Phase 8 |
| OD-03 | Production email domain | Phase 8 (admins cannot sign in outside development without it) |
| OD-04 | File storage provider | Phase 4 production files, Phase 8 |
| OD-05 | PDF library (proposed Prawn) | Phase 3 |
| OD-07 | GST and international tax treatment | Before real invoices (Phase 8) |
| OD-08 | Backup retention | Phase 8 |
| OD-10 | Hourly rates by staff and project (proposed: per project membership, else project default) | Phase 4 |
| OD-12 | Privacy policy, terms, data retention text | Launch |
| OD-13 | Real portfolio, testimonials with permission | Only if portfolio or testimonials return |
| OD-14 | Agency legal name, NZBN, GST number, address, bank details | Phase 6 issuing |
| OD-15 | Error monitoring provider | Phase 8 |
| OD-16 | Bank accounts per currency | Phase 6 |
| OD-17 | Refund policy | Phase 6 |
| OD-18 | Internal cost rates for profitability | Phase 7 |
| ADR-020 | Pagy for pagination | Phase 3 |

Resolved during planning: RSpec (ADR-002), single admin area (ADR-005),
partial components (ADR-006), emailed admin MFA codes (ADR-010), self-hosted
fonts (ADR-019), Action Text for CMS rich text (ADR-026), four staff flags off by default (A-04 / OD-09), signed-link
proposal acceptance (OD-06), launch all at once after Phase 8 (OD-11).
