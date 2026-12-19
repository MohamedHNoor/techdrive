# Build Plan

Features in build order, grouped by PRD phase. Each item is one
`/feature` -> `/implement` -> `/complete` cycle. Task IDs in brackets map to
the detailed checklist in `docs/project-plan.md`.

Run `/feature` to spec the next unchecked item, or `/feature 12` to pick one.
Keep completed items checked and append new features as the project grows.
Do not renumber completed features; their archived specs refer to those IDs.

## Phase 1 - Foundation

- [x] 1. **RSpec test suite and CI** - rspec-rails, FactoryBot, Capybara, WebMock, spec job with PostgreSQL in GitHub Actions and `bin/ci` [P1-02]
- [x] 2. **UUID keys and base configuration** - UUID primary keys, NZ time zone and formats, SSL and host settings, CSP, encryption keys [P1-03, P1-04]
- [x] 3. **Brand themes, fonts and layouts** - dark and light themes with a site-wide light/dark toggle, self-hosted fonts, public, auth, admin, portal and mailer layouts with responsive drawer [P1-08, P1-09, P1-11]
  - [x] 3a. **Themes, fonts and public layout** - dark and light themes, self-hosted fonts, site-wide light/dark toggle, shared head, flash region, skip link, public layout with right-side drawer [P1-08, P1-09, P1-11 part]
  - [x] 3b. **App, auth and mailer layouts** - auth, admin and portal layouts with sidebar drawer, mailer layouts, dev-only layout preview [P1-11 part]
- [x] 4. **Core UI components and styleguide** - buttons, cards, badges, form builder, alerts, toasts, modals, confirm dialog, dropdown, sidebar, breadcrumbs, empty and loading states [P1-12, P1-13]
  - [x] 4a. **Display components and styleguide** - buttons, cards, badges, status badges, alerts, breadcrumbs, dropdown, sidebar navigation, empty and loading states, styleguide page, remove hello controller [P1-13 part]
  - [x] 4b. **Form builder and fields** - TechDriveFormBuilder with labelled fields, hints, select, textarea, checkbox and toggle, error summary with aria-describedby [P1-12]
  - [x] 4c. **Toasts, modal and confirm dialog** - toast, modal and confirm components with their Stimulus controllers, Turbo confirm override [P1-13 part]
- [x] 5. **Authentication and audit log** - invitation-only sign-in, session expiry, deactivation, password reset, first-admin task, audit log of security events [P1-05, P1-06, P1-15]
- [x] 6. **Authorization and application areas** - Pundit default deny, /admin, /portal and public areas, actor routing, minimal client organisations and memberships, route-walk security spec [P1-07, P1-10, P1-14, P1-20]
- [x] 7. **Staff management and permissions** - admins invite staff, set role and four flags, deactivate and reactivate [P1-17]
- [x] 8. **Administrator email MFA** - emailed 6-digit code on every new admin session, expiry, attempt limit, rate-limited resend [P1-16]
- [x] 9. **Account settings and sessions** - profile, password change, session list and revoke, session cleanup job, authenticated Action Cable [P1-18, P1-19]

## Phase 2 - Public website and CMS

- [x] 10. **CMS foundation** - Active Storage, publish/draft, slugs, ordering, Action Text rich text, site settings, media library [P2-01 to P2-05]
- [x] 11. **Pages, sections and navigation** - editable pages and homepage sections, header and footer links [P2-06, P2-07]
- [x] 12. **Services** - admin-managed services with images and SEO, public index and detail [P2-08]
- [x] 15. **Sitemap** - `sitemap.xml` listing the public pages, and a Sitemap line in `robots.txt` [P2-18 part]
- [x] 16. **Enquiry form and email pipeline** - `/contact` page with a spam-protected enquiry form stored as a lead ("Start a project" and the header Contact link go there, and it joins the sitemap), Resend setup, acknowledgement and admin emails, delivery log, admin enquiry list [P2-14 to P2-17, P2-20]
  - [x] 16a. **Contact page, enquiry form and enquiry list** - `/contact` page with a spam-protected enquiry form (honeypot, timing check, rate limit, consent, country, service and timeline; no budget field, owner decision 2026-12-07) stored as a lead, a thank-you page, "Start a project" and the header Contact link go there, `/contact` joins the sitemap, read-only admin enquiry list and detail, axe helper and enquiry journey system spec [P2-14, P2-17 part, P2-20]
  - [x] 16b. **Enquiry emails and delivery log** - Resend setup, `email_deliveries` with delivery tracking, acknowledgement and new-enquiry emails with HTML and text parts, retry and failure handling, admin-only email delivery log [P2-15, P2-16, P2-17 part]

Features 13 (Portfolio and case studies) and 14 (Testimonials and FAQs) were
dropped on 2026-12-07. The V2 redesign removed the website content screens and
every public page except home, privacy and terms, and there is no real
portfolio or testimonial content yet. Add them back with `/feature` when there
is. Their numbers are not reused.

## Phase 3 - CRM and proposals

- [x] 17. **Client organisations and invitations** - full organisation records, contacts with roles and flags, email invitations into the portal [P3-01 part, P3-02, P3-03]
  - [x] 17a. **Client organisation records and admin screens** - complete organisation fields and `invited_by_id` on memberships, `Admin::ClientOrganizationPolicy` (administrators and staff with `can_manage_leads`), client list, create, edit and archive, overview page with Profile and Contacts tabs, table and tabs components [P3-01 part, P3-02 part]
  - [x] 17b. **Client contacts and portal invitations** - invite owners and collaborators with billing and approver flags (new or existing client users), `Clients::Invite`, `InvitationMailer.client_invitation`, acceptance into `/portal`, resend, change role and flags, deactivate a contact [P3-02 part, P3-03]
- [x] 18. **Lead management** - lead list with search, filters and pagination, lead detail with activity timeline and notes, Pagy (confirm ADR-020) with pagination and timeline components [P3-01 part, P3-04, P3-05]
- [x] 19. **Pipeline, assignment and notifications** - Kanban with keyboard alternative, stage history, lost and archive, assignment, live in-app notifications [P3-06, P3-07]
  - [x] 19a. **Pipeline, stage history, lost and archive** - pipeline columns on leads, Kanban at `/admin/leads/pipeline` with drag and drop and a keyboard stage select, every stage change on the activity timeline, mark lost with a reason, archive and restore, kanban components and `kanban` Stimulus controller [P3-06]
  - [x] 19b. **Assignment and live notifications** - `assigned_to_id`, assign a lead with a timeline entry, staff see and work on leads assigned to them, assignee filter, `notifications` table, `Notifications::Notifier`, live bell with unread count over Turbo Streams, notifications page, `enquiry.received` and `lead.assigned` events [P3-07]
- [x] 20. **Follow-ups and reminders** - follow-ups per lead, my follow-ups, reminder emails [P3-08]
- [x] 21. **Proposal builder and PDFs** - document numbering, proposals with items, milestone schedules, tax, totals, PDF, amount component and `money` helper (confirm OD-05) [P3-01 part, P3-09 to P3-11]
  - [x] 21a. **Money, amounts and document numbering** - `money(cents, currency)` helper, `Rounding.half_up`, `Currency.default_for(country)`, amount component, `document_sequences` and `Documents::NumberAllocator` with a concurrency spec [P3-01 part, P3-09]
  - [x] 21b. **Proposal drafts and line items** - `proposals` and `proposal_items`, `Admin::ProposalPolicy` (`can_manage_leads`), proposal list, draft a proposal for a lead or a client organisation with every PRD §7 field, line items with the `line-items` Stimulus controller, server-side totals and tax, proposals on the lead page and the organisation Proposals tab [P3-10 part]
  - [x] 21c. **Milestone schedules** - `proposal_milestones`, percentage schedules where the last milestone takes the rounding remainder, milestones in the builder and preview [P3-10 part]
  - [x] 21d. **Proposal PDF** - Prawn and prawn-table (OD-05 confirmed 2026-12-14), `ProposalSnapshot` builder, `ProposalPdf` rendered only from a snapshot, authorized download of a draft PDF rendered on request and marked as a draft (the stored PDF moves to 22) [P3-11 part]
- [x] 22. **Proposal issue and acceptance** - numbered issue with snapshot and email, `GenerateDocumentPdfJob` and the private `pdf` attachment rendered from the stored snapshot, signed-link accept or reject, expiry, revisions [P3-11 part, P3-12 to P3-14]
  - [x] 22a. **Proposal issue** - number, snapshot and SHA-256 digest under a lock, issuing needs an expiry of today or later and one line item, issued proposals read-only, `GenerateDocumentPdfJob` and the private `pdf` attachment from the stored snapshot, stored-PDF download, `ProposalMailer.issued` with the PDF attached, `proposal.issued` audit and timeline entry, a lead at New, Contacted or Qualified moves to Proposal Sent [P3-11 part, P3-12]
  - [x] 22b. **Proposal review link** - signed expiring token (`generates_token_for`, 30 days or the expiry, whichever is sooner), the link in the issued email, `/proposal_reviews/:token` review page from the snapshot, the first view marks the proposal `viewed` [P3-13 part]
  - [x] 22c. **Proposal accept or reject** - `proposal_acceptances`, name, email and terms acknowledgement, optional rejection reason, `Crm::ProposalAcceptance` under a lock with status, expiry and digest checks, audit, staff notification, `ProposalMailer.accepted`, the link stops working after a decision [P3-13 part]
  - [x] 22d. **Proposal expiry and revisions** - `ProposalExpiryJob` on a recurring schedule, `expired` status, `Crm::ProposalRevision` copies an issued proposal into a new draft linked by `revision_of_id` [P3-13 part, P3-14]
- [x] 23. **Lead conversion and dashboard v1** - convert a won lead into organisation and contact once only, admin dashboard first version [P3-15, P3-16]

## Phase 4 - Project management

- [ ] 24. **Projects and staff assignment** - projects with billing terms and currency, team and manager, conversion creates the project from proposal terms [P4-01 to P4-03]
- [ ] 25. **Phases and milestones** - phases, milestones with transitions to submitted, finance-gated billing fields [P4-04]
- [ ] 26. **Tasks** - task list and board, comments, attachments, my tasks [P4-05]
- [ ] 27. **Time tracking and approval** - timers and manual entries, one running timer per user, approval with rate snapshot [P4-06, P4-07]
- [ ] 28. **Project files** - private storage, authorized downloads, categories, visibility, versions [P4-08, P4-09, P4-11]
- [ ] 29. **Project activity and workload** - project timeline, staff workload page [P4-10]

## Phase 5 - Client portal

- [ ] 30. **Portal dashboard and project view** - client-scoped dashboard, project progress, milestones, client-visible activity [P5-01, P5-02]
- [ ] 31. **Project conversations** - real-time client and internal conversations, attachments, read status, message emails, notification preferences [P5-03 to P5-05]
- [ ] 32. **Milestone approvals** - submission emails, client approve or request changes, decision records [P5-06]
- [ ] 33. **Change requests** - client submission, staff quote, client decision, apply approved changes [P5-07]
- [ ] 34. **Portal files, members and profile** - client file sharing, owner-managed organisation members, profile and sessions, isolation spec suite [P5-08 to P5-11]

## Phase 6 - Billing and payments

- [ ] 35. **Billing settings and invoice builder** - agency billing details, invoices and items, fixed, milestone and hourly invoices with billing claims [P6-01 to P6-03]
- [ ] 36. **Invoice issue, void and credit notes** - numbered issue with snapshot, PDF and email, voiding, credit notes [P6-04, P6-05]
- [ ] 37. **Client invoice portal** - client invoice list and detail, PDF download, payment proof upload, dashboard widgets [P6-06]
- [ ] 38. **Payments, bank transfers and receipts** - payment recording and allocation, bank transfers, unallocated handling, receipts with PDF and email [P6-07, P6-08]
- [ ] 39. **Stripe Checkout and webhooks** - Pay Now, verified idempotent webhook processing, live payment status [P6-09, P6-10]
- [ ] 40. **Refunds and reconciliation** - refunds, needs-attention page, webhook retry, daily Stripe reconciliation [P6-11, P6-12, P6-14]
- [ ] 41. **Overdue invoices and reminders** - overdue marking, reminder schedule, financial dashboard widgets, concurrency specs [P6-13, P6-15, P6-16]

## Phase 7 - Reports and operations

- [ ] 42. **Reports and CSV exports** - financial, CRM, project and workload reports grouped by currency, safe CSV [P7-01 to P7-05]
- [ ] 43. **Complete admin dashboard** - every PRD 5.1 metric with currency separation [P7-06]
- [ ] 44. **Settings area and audit log viewer** - consolidated agency settings, searchable audit log [P7-07, P7-08]

## Phase 8 - Production readiness

- [ ] 45. **Security, accessibility and performance review** - risk register walk-through, policy audit, WCAG 2.2 AA review, N+1 and query review [P8-01 to P8-03]
- [ ] 46. **Staging and production infrastructure** - hosting, deployment pipeline, storage buckets, email domain, Stripe live setup [P8-04 to P8-08]
- [ ] 47. **Monitoring, backups and runbooks** - error tracking, uptime and job alerts, backups with restore drill, runbooks [P8-09, P8-10, P8-12, P8-13]
- [ ] 48. **End-to-end verification and launch** - staging pass over every PRD acceptance criterion, launch checklist, go-live [P8-11, P8-14]
