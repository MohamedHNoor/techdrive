# TechDrive - Project Overview

<!-- blueprint:source-hash 2b343a30bbbba2cf0c062b06f5ea6e4a181515353040be0b5851e68d9e008d4b -->

> One Rails 8.1 app that runs the TechDrive agency (techdrive.dev) end to end: public site, CRM and proposals, project delivery, client portal, billing and reports. Detailed references live in `docs/` (PRD, architecture, schema, authorization, design system, integrations, testing, deployment, decisions).

## Problem

A new NZ web agency would otherwise juggle a marketing site, CRM, proposal tool, project tracker, email threads and invoicing in separate products. This platform covers the whole lifecycle in one place: Visitor -> Enquiry -> Lead -> Proposal -> Client -> Project -> Milestones -> Invoice -> Payment -> Receipt -> Completion.

## Users

- **Visitors** - read about the agency's services, submit an enquiry.
- **Administrators** - everything: staff, permissions, clients, CRM, proposals, projects, finance, content, settings, reports, audit log.
- **Staff** - see only assigned projects and assigned leads. Four flags, all off by default: `can_manage_leads`, `can_manage_content`, `can_view_finance`, `can_manage_finance` (manage implies view).
- **Client users** - belong to one or more client organisations. Role `owner` (whole organisation, invites colleagues) or `collaborator` (only projects they are added to), plus flags `billing_contact` and `approver` (owners have both).
- A user is never both staff and a client contact. No public sign-up: staff are invited by admins, clients by invitation.

## Usage model

- One agency (single tenant), under 20 staff, a few hundred client users. No scaling work.
- Internet-facing; visitors and clients are untrusted. Strict client-organisation isolation; staff limited to assigned work unless flagged.
- Required: admin MFA, rate limiting, enquiry spam protection (honeypot, timing, rate limit; no CAPTCHA unless needed), private files via authorized short-lived links, Stripe signature verification, idempotent payments, audit logging, secrets in env vars, dependency checks, backups with restore drill, WCAG 2.2 AA.
- Financial integrity: transactions plus row locks on every money change; DB constraints against over-payment and cross-currency allocation.
- Non-requirements: multi-tenancy, SaaS billing, high availability beyond one server, compliance certification.

## Core rules (apply to every feature)

- **Currency**: NZD default for NZ, USD otherwise; overridable before terms are agreed. Every proposal, project, invoice and payment has a currency. Never add NZD and USD; show per-currency totals. No conversion.
- **Money**: `bigint *_cents` only. Tax per line in basis points plus label, never inferred from currency.
- **Immutable documents**: accepted proposals, issued invoices, receipts, credit notes keep a `snapshot`; fix by void or credit note. Never hard-delete financial records.
- **Payments**: recorded only from verified Stripe webhooks or admin-recorded bank transfers, exactly once. Stripe pays the full outstanding balance of one invoice. Excess is held unallocated and flagged. Client payment proof never marks paid. Success redirects never confirm payment.
- **Billing claims**: a time entry or milestone is on at most one live invoice; voiding releases it.
- **Proposal acceptance**: signed expiring link; recipient confirms name, email, ticks terms; record time, IP, user agent, snapshot digest. Not an e-signature.
- **Approvals** record user and time; commercial changes need client approval first.
- **Content honesty**: no invented metrics, portfolio or testimonials; testimonials need recorded permission; empty sections are hidden.
- **Authorization**: Pundit default deny; every action authorized; load records through policy scopes or authorized parents; never trust IDs, roles, statuses or amounts from client params; portal misses return 404.

## Features

Build order from `build-plan.md`. Headline: the full agency lifecycle, with billing (35-41) the highest-risk area.

**Phase 1 - Foundation**
1. **RSpec test suite and CI** - rspec-rails, FactoryBot, Capybara, WebMock; spec job in GitHub Actions and `bin/ci`.
2. **UUID keys and base configuration** - UUID PKs, NZ time zone, SSL/hosts, CSP, encryption keys.
3. **Brand themes, fonts and layouts** - two daisyUI themes with a site-wide light/dark toggle, self-hosted fonts, five layouts. Split: 3a themes, fonts and public layout; 3b auth, admin, portal and mailer layouts.
4. **Core UI components and styleguide** - ERB partial components and form builder. Split: 4a display components and styleguide; 4b form builder and fields; 4c toasts, modal and confirm dialog.
5. **Authentication and audit log** - invitation-only sign-in, session expiry, first-admin task, security audit events.
6. **Authorization and application areas** - Pundit, `/admin`, `/portal`, public area, minimal client organisations.
7. **Staff management and permissions** - invite staff, role, four flags, deactivate.
8. **Administrator email MFA** - emailed code on every new admin session.
9. **Account settings and sessions** - profile, password, session revoke, authenticated Action Cable.

**Phase 2 - Public website and CMS**
10. **CMS foundation** - Active Storage, publish/draft, slugs, Action Text rich text, site settings, media.
11. **Pages, sections and navigation** - pages, sections, header and footer links.
12. **Services** - services with images and SEO.
15. **Sitemap** - `sitemap.xml` for the public pages; Sitemap line in `robots.txt`.
16. **Enquiry form and email pipeline** - `/contact` form to lead ("Start a project" and header Contact link there), Resend, acknowledgement and admin emails, delivery log, admin enquiry list. Split: 16a contact page, enquiry form (no budget field, owner decision 2026-12-07) and read-only enquiry list; 16b Resend, enquiry emails and delivery log.

The public site is a fixed home page plus contact, privacy and terms. Content data changes through the content script (`db/content/populate.rb`) and migrations; the admin content screens and public service pages built in 10-12 were removed by owner decision on 2026-12-05. Features 13 (portfolio) and 14 (testimonials and FAQs) were dropped on 2026-12-07 until real content exists; their numbers are not reused.

**Phase 3 - CRM and proposals**
17. **Client organisations and invitations** - organisations, contacts, portal invitations. Split: 17a organisation records and admin screens (table and tabs components); 17b contacts and portal invitations. P3-01 groundwork moves to first use: Pagy, pagination and timeline to 18; amount and `money` to 21.
18. **Lead management** - list, search, detail, timeline, notes.
19. **Pipeline, assignment and notifications** - Kanban, assignment, live notifications.
20. **Follow-ups and reminders** - per-lead follow-ups with reminder emails.
21. **Proposal builder and PDFs** - numbering, items, milestone schedules, PDF.
22. **Proposal issue and acceptance** - issue with snapshot, signed-link decision, revisions.
23. **Lead conversion and dashboard v1** - won lead to organisation and contact once.

**Phase 4 - Project management**
24. **Projects and staff assignment** - projects, team, conversion creates project from proposal terms.
25. **Phases and milestones** - structure and transitions to submitted.
26. **Tasks** - list, board, comments, attachments.
27. **Time tracking and approval** - timers, manual entries, approval with rate snapshot.
28. **Project files** - private, versioned, authorized downloads.
29. **Project activity and workload** - timeline and workload page.

**Phase 5 - Client portal**
30. **Portal dashboard and project view** - client-scoped progress and milestones.
31. **Project conversations** - realtime client and internal threads.
32. **Milestone approvals** - approve or request changes.
33. **Change requests** - submit, quote, decide, apply.
34. **Portal files, members and profile** - sharing, owner member management, isolation specs.

**Phase 6 - Billing and payments**
35. **Billing settings and invoice builder** - fixed, milestone, hourly invoices with claims.
36. **Invoice issue, void and credit notes** - numbered snapshot, PDF, email.
37. **Client invoice portal** - client invoice views, payment proof.
38. **Payments, bank transfers and receipts** - allocation, unallocated handling, receipts.
39. **Stripe Checkout and webhooks** - Pay Now, idempotent webhook processing.
40. **Refunds and reconciliation** - refunds, needs-attention, daily reconciliation.
41. **Overdue invoices and reminders** - overdue marking, reminders, concurrency specs.

**Phase 7 - Reports and operations**
42. **Reports and CSV exports** - per-currency financial, CRM, project, workload reports.
43. **Complete admin dashboard** - all PRD 5.1 metrics.
44. **Settings area and audit log viewer** - consolidated settings, audit search.

**Phase 8 - Production readiness**
45. **Security, accessibility and performance review**.
46. **Staging and production infrastructure** - hosting, pipeline, storage, email domain, Stripe live.
47. **Monitoring, backups and runbooks** - alerts, restore drill.
48. **End-to-end verification and launch** - all PRD acceptance criteria, go-live.

## Data model

All tables: `id uuid` PK, timestamps, real FKs (RESTRICT), enums as strings with check constraints, money as `bigint *_cents` plus `currency char(3) IN ('NZD','USD')`. Full columns and constraints: `docs/database-schema.md` (locked contract for later features).

### Identity (features 2, 5-9, 17)
- **User**: `email_address` (unique, lowercased), `password_digest`, `name`, `time_zone` (default Pacific/Auckland), `invitation_sent_at`, `invitation_accepted_at`, `last_sign_in_at`, `deactivated_at`. Has sessions, one staff membership, organisation memberships.
- **Session**: `user_id`, `ip_address`, `user_agent`, `last_active_at`, `mfa_code_digest`, `mfa_code_sent_at`, `mfa_code_attempts`, `mfa_verified_at`.
- **StaffMembership**: `user_id` (unique), `role` (admin/staff), `job_title`, four `can_*` booleans, `deactivated_at`.
- **ClientOrganization**: `name`, `country char(2)`, `default_currency`, `status` (active/inactive/archived); feature 17 adds billing email, phone, address, `tax_identifier`, `notes`, `archived_at`.
- **OrganizationMembership**: `user_id`, `client_organization_id` (unique pair), `role` (owner/collaborator), `billing_contact`, `approver`, `invited_by_id`, `deactivated_at`.
- **AuditLog** (append-only): `actor_id`, `actor_label`, `action` (e.g. `invoice.issued`), polymorphic `auditable`, `client_organization_id`, `project_id`, `visibility` (internal/client), `metadata jsonb`, `ip_address`, `user_agent`, `request_id`.

### CMS and enquiries (10-12, 15-16)
- **SiteSetting** (singleton): agency name, tagline, contact details, `social_links jsonb`, footer, default SEO, `time_zone`; billing fields added in 35 (`legal_name`, `nzbn`, `gst_number`, `default_tax_rate_bps`, `default_tax_label`, `invoice_payment_terms_days`, `bank_instructions_nzd/usd`, `reminder_offsets_days int[]`).
- **Page** (`slug`, `title`, `status`, SEO, `system`) has many **PageSection** (`kind`, `position`, `status`, heading, body, CTAs, `media_asset_id`, `items jsonb`).
- **NavigationLink** (`location`, `label`, `url`, `position`, `status`); **MediaAsset** (`title`, `alt_text`, `decorative`, file).
- **Service** (`name`, `slug`, `summary`, `description`, image, `position`, `status`, SEO).
- **Faq** (stored, not shown on the site).
- **Lead**: contact fields, `country`, `service_id`, `service_label`, `timeline`, `description`, `source`, `stage` (new/contacted/qualified/proposal_sent/negotiation/won/lost), consent and submission metadata; feature 18+ adds `budget_cents`, `currency`, `assigned_to_id`, `position`, `lost_reason`, `archived_at`, `converted_at`, `client_organization_id`, `project_id`.
- **EmailDelivery**: `mailer`, `action`, `recipient`, polymorphic `record`, `status`, `provider_message_id`, `attempts`, timestamps, error fields.

### CRM (17-23)
- **LeadActivity** (`lead_id`, `actor_id`, `kind`, `body`, `metadata`, `occurred_at`); **FollowUp** (`lead_id`, `assigned_to_id`, `due_at`, `completed_at`, `reminder_sent_at`).
- **DocumentSequence** (`document_type`, `year`, `last_value`; locked increment).
- **Proposal**: `lead_id` or `client_organization_id`, `revision_of_id`, `number`, `title`, recipient, scope, deliverables, timeline, `billing_model`, `currency`, totals, tax, terms, `expires_on`, `status` (draft/sent/viewed/accepted/rejected/expired), `snapshot`, `snapshot_digest`. Has many **ProposalItem** (`quantity`, `unit_amount_cents`, `amount_cents`) and **ProposalMilestone** (`percentage_bps`, `amount_cents`); has one **ProposalAcceptance** (`decision`, signer, `snapshot_digest`, IP, `decided_at`).
- **Notification** (`recipient_id`, `actor_id`, `event`, polymorphic `notifiable`, `params`, `read_at`).

### Projects and portal (24-34)
- **Project**: `client_organization_id`, `proposal_id`, `name`, `project_type`, `billing_model`, `currency`, `agreed_budget_cents`, `default_hourly_rate_cents`, dates, `status` (draft/planning/active/on_hold/awaiting_client/completed/cancelled/archived), `project_manager_id`, `progress_percent`.
- **ProjectMembership** (`role` staff/client_collaborator, `hourly_rate_cents`); **ProjectPhase**.
- **Milestone**: phase, title, deliverables, `due_on`, `status` (pending/in_progress/submitted/changes_requested/approved/completed), `requires_client_approval`, `submission_round`, `billable`, `billing_amount_cents`, `currency`, `invoice_item_id`.
- **Task** (`assignee_id`, `priority`, `status` todo/in_progress/in_review/blocked/completed, estimates, `actual_minutes`) has many **TaskComment**.
- **TimeEntry**: user, project, task, `work_date`, timer times, `duration_minutes`, `billable`, `status` (running/draft/submitted/approved/rejected), approval, `rate_cents`, `currency`, `invoice_item_id`; one running timer per user.
- **ProjectFile**: `category`, `visibility` (internal default/client), `version_group_id`, `version_number`, private file.
- **Conversation** (`kind` client/internal) has many **Message** and **ConversationRead**.
- **ChangeRequest** (`status`, impacts, `cost_impact_cents`, `quote_version`) with **ChangeRequestApproval**; **MilestoneApproval** (`decision`, `submission_round`); **NotificationPreference**.

### Billing (35-41)
- **Invoice**: organisation, project, `number`, `kind`, `status` (draft/issued/partially_paid/paid/overdue/voided), `currency`, dates, `subtotal/tax/total_cents`, `amount_paid_cents`, `credited_cents`, generated `outstanding_cents`, `snapshot`, void fields, reminder and Stripe session fields. Has many **InvoiceItem** (`kind`, `quantity`, amounts, `tax_rate_bps`, `tax_cents`, `source_milestone_id`).
- **Payment** (`method` stripe/bank_transfer, `status`, `amount_cents`, `allocated_cents`, `refunded_cents`, `provider_reference` unique per method) has many **PaymentAllocation** (same-currency composite FKs) and **Refund**; has one **Receipt** (`number`, `snapshot`).
- **CreditNote** (`invoice_id`, `number`, `total_cents`, `reason`, `snapshot`); **StripeWebhookEvent** (`stripe_event_id` unique, `event_type`, `payload`, `status`, `attempts`).

## Tech stack

- **Rails 8.1 / Ruby 3.4.4 / PostgreSQL** - monolith, ERB views.
- **Hotwire + Stimulus + importmap + Propshaft** - interactivity without an SPA.
- **Tailwind v4 + daisyUI 5** - CSS-first themes: `techdrive-dark` on every layout, `techdrive-portal` (light) on the portal body.
- **Solid Queue / Cable / Cache** - jobs and recurring jobs, realtime, cache.
- **Rails auth generator** - invitation-only; admins verify each new session with an emailed 6-digit code (10 min, 5 attempts, rate-limited resend).
- **Pundit** - authorization; namespaces `Public::`, `Admin::` (admins and staff), `Client::` (`/portal`), `Webhooks::`.
- **Action Mailer + Resend** - queued, logged email.
- **Stripe Checkout + webhooks** - payments, no Stripe.js.
- **Active Storage** - private and public buckets.
- **Action Text** - CMS rich text (ADR-026): Trix editor, in-text uploads off, sanitized on render.
- **Prawn** (proposed) - PDFs rendered from snapshots.
- **ERB partial components** - `app/views/components/` with strict locals.
- **Services** - `app/services/<domain>/` for multi-model workflows only.
- **RSpec, FactoryBot, Capybara, WebMock** - tests; GitHub Actions CI.
- Proposed gems: pundit, pagy, prawn, stripe, resend, aws-sdk-s3, mission_control-jobs (optional).

## Monetization

Not a product for sale. The platform helps the agency win and bill client work (fixed, milestone, hourly) via Stripe and bank transfer. No subscription revenue in v1.

## UI/UX

- Themes: `techdrive-dark` on every layout, no theme toggle (ADR-027, superseded 2026-12-02). The portal puts light `techdrive-portal` on its body; the sidebar stays dark.
- Palette: Midnight #0B1220, Navy #162338, Teal #14B8A6, Sky #38BDF8, Mint #5EEAD4, Indigo #6366F1, Slate #334155, Light Grey #E2E8F0, Cloud White #F8FAFC.
- Fonts: Space Grotesk headings, Inter body, JetBrains Mono for amounts and codes (self-hosted).
- Hero: Midnight background, teal and blue accents, left-aligned "Digital products that drive real business growth." with "Start a Project" and "View Our Work"; separate laptop image, no text in images.
- Amounts always show the currency code (`NZD 1,250.00`). Tables become cards on mobile; drawer navigation collapses.
- Main routes:
  - `/`, `/contact`, `/privacy`, `/terms`, `/sitemap.xml` - public site.
  - `/login`, `/logout`, `/forgot-password`, `/reset-password/:token`, `/invitations/:token`, `/mfa/challenge`, `/proposal_reviews/:token` - auth and signed links.
  - `/admin` - dashboard, leads (pipeline), client organisations, proposals, projects, tasks, time, invoices, payments, messages, staff, content, reports, settings.
  - `/portal` - dashboard, projects, conversations, files, milestones, change requests, proposals, invoices, payments, organisation members, profile.
  - `/webhooks/stripe`, `/up`.

## Deployment

- Launch once, after Phase 8. Staging from Phase 5 with fake data and Stripe test mode.
- Shape: one container (Puma + Thruster), Solid Queue in Puma or a `bin/jobs` process; PostgreSQL with primary, queue, cache, cable databases; private and public object storage; health check `/up`.
- Domain: techdrive.dev (OD-02), reaching the app only through `APP_HOST`.
- Env vars: `APP_HOST`, `MAIL_FROM`, `ADMIN_NOTIFICATION_EMAIL`, `RESEND_API_KEY`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, storage credentials, `RAILS_MASTER_KEY`, optional `SOLID_QUEUE_IN_PUMA`.
- Recurring jobs: session cleanup, follow-up reminders, proposal expiry, overdue invoices, payment reminders, Stripe reconciliation.
- Backups with point-in-time recovery and a restore drill before launch.

> TODO: host (OD-01; proposed Kamal on a Sydney server with managed PostgreSQL, or Render), email domain with SPF/DKIM/DMARC (OD-03; admins cannot sign in outside development without it), storage provider (OD-04), backup retention (OD-08).

## Open questions

> Open decisions from `project-plan.md` section 10. Each blocks only the feature that needs it; resolve in the plans (and `docs/decisions.md`), then re-run /overview.

| ID | Decision | Blocks |
|---|---|---|
| OD-05 | PDF library (proposed Prawn) | 21 |
| ADR-020 | Pagy pagination | 18 |
| OD-04 | File storage provider | 28 (production), 46 |
| OD-10 | Hourly rates per staff and project | 27 |
| OD-14 | Agency legal and bank details | 35-36 issuing |
| OD-16 | Bank accounts per currency | 38 |
| OD-17 | Refund policy | 40 |
| OD-18 | Internal cost rates for profitability | 42 |
| OD-07 | GST and international tax treatment | real invoices, 48 |
| OD-01, 03, 08, 15 | Host, email domain, backup retention, error monitoring | 46-47 |
| OD-12 | Privacy, terms and data retention text | 48 |
| OD-13 | Real portfolio and testimonials with permission | only if they return |
