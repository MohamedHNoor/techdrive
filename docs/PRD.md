# TECHDRIVE — PRODUCT REQUIREMENTS DOCUMENT

**Version:** 1.0  
**Status:** Approved requirements baseline; technical decisions subject to implementation planning  
**Product:** TechDrive Agency Management Platform  
**Application type:** Full-stack Ruby on Rails web application  
**Primary market:** New Zealand and international clients  
**Default currencies:** NZD for New Zealand clients, USD for international clients

---

## 1. Product Overview

TechDrive is a web development and software engineering agency platform combining:

1. A public marketing and portfolio website.
2. An internal administration and CRM dashboard.
3. Staff project management tools.
4. A collaborative client portal.
5. Project billing, invoicing and payment processing.
6. Content management and business reporting.

The platform will be developed as a Ruby on Rails monolithic application using PostgreSQL, Hotwire, Turbo Frames, Turbo Streams, Stimulus, Tailwind CSS v4 and DaisyUI.

The application must support the full agency lifecycle:

**Visitor → Enquiry → Lead → Proposal → Client → Project → Milestones → Invoice → Payment → Receipt → Project Completion**

### 1.1 Product objectives

- Attract and convert prospective clients.
- Centralise agency operations.
- Manage staff, clients and projects.
- Provide transparent project collaboration.
- Support fixed-price, hourly and milestone-based billing.
- Collect payments securely through Stripe.
- Track manually verified bank transfers.
- Generate and deliver invoices and receipts.
- Reduce manual administration through automation.
- Provide financial and operational reporting.

### 1.2 Product scope

The system is designed for a single agency with multiple staff users and multiple client organisations.

It is not initially a multi-agency SaaS platform.

### 1.3 Branding

**Working name:** TechDrive  
**Tagline:** Digital products. Built to perform.

Brand values:

- Professionalism
- Reliability
- Technical excellence
- Transparency
- Collaboration
- Performance

The agency name and domain remain subject to availability and trademark verification.

---

## 2. Technology Stack

| Layer | Technology |
|---|---|
| Backend | Ruby on Rails 8.x |
| Language | Ruby |
| Database | PostgreSQL |
| Views | ERB |
| Styling | Tailwind CSS v4 |
| UI components | DaisyUI |
| Frontend interactions | Hotwire, Turbo Frames, Turbo Streams |
| JavaScript | Stimulus |
| Authentication | Rails authentication generator |
| Authorization | Pundit |
| Email | Resend and Action Mailer |
| Payments | Stripe |
| Background jobs | Solid Queue |
| Realtime updates | Turbo Streams and Action Cable |
| File management | Active Storage |
| PDF generation | Prawn or an appropriate HTML-to-PDF library |
| Testing | Rails test framework and system tests |
| CI/CD | GitHub Actions |
| Hosting | To be determined |

### 2.1 Architectural principles

- Use a Rails monolith rather than separate frontend and backend applications.
- Follow Rails conventions.
- Use RESTful controllers and resourceful routes.
- Keep business logic out of controllers and views.
- Use service objects for complex workflows.
- Use Pundit policies for authorization.
- Use background jobs for email, PDF generation and notifications.
- Use Turbo Frames for partial-page updates.
- Use Turbo Streams for realtime updates.
- Use Stimulus for interactions that require client-side JavaScript.
- Use database transactions for critical financial operations.
- Use UUIDs for business entity identifiers.
- Use integer minor units for financial amounts.
- Avoid unnecessary third-party dependencies.

---

## 3. User Roles and Access Control

### 3.1 Administrator

The administrator can:

- Access the complete agency dashboard.
- Manage staff accounts and permissions.
- Manage clients and client organisations.
- Manage enquiries, leads and proposals.
- Create and manage projects.
- Assign staff to projects.
- Manage milestones, tasks and change requests.
- Create, issue and manage invoices.
- Verify bank transfer payments.
- Manage Stripe payment records.
- View financial reports.
- Manage public website content.
- Configure agency settings.
- Review audit logs.

### 3.2 Staff

Staff users can:

- Access assigned projects.
- Manage authorised tasks and milestones.
- Communicate with assigned clients.
- Upload project documents.
- Record billable time.
- Manage authorised leads and follow-ups.
- Respond to change requests.
- Update project progress.

Staff permissions must be configurable. Financial management and agency settings must not be available to ordinary staff by default.

### 3.3 Client

Client users can:

- Access their organisation's authorised projects.
- View project progress.
- Review milestones and deliverables.
- Approve or request revisions.
- Send and receive project messages.
- Upload and download authorised files.
- Submit change requests.
- Review proposals and invoices.
- Pay invoices through Stripe.
- Download receipts.
- View payment history.
- Update their profile.

A client organisation may have multiple users, with configurable billing and approval permissions.

---

## 4. Public Website

### 4.1 Pages

The public website must include:

- Home
- About
- Services
- Portfolio
- Individual case studies
- Development process
- Pricing or service packages
- Contact
- Privacy Policy
- Terms and Conditions

### 4.2 Homepage

The homepage must contain:

1. Header with logo and navigation.
2. Hero section.
3. Agency introduction.
4. Service highlights.
5. Featured portfolio projects.
6. Development process.
7. Reasons to work with TechDrive.
8. Testimonials.
9. Frequently asked questions.
10. Project enquiry CTA.
11. Footer.

**Hero design:**

- Midnight Navy background.
- Teal and blue visual accents.
- High-resolution laptop image displaying a coding environment.
- Responsive layout.
- Left-aligned headline and CTA.
- Hero artwork separated from HTML text.
- No text baked into the hero image.

Suggested headline:

**Digital products that drive real business growth.**

Suggested description:

We design and develop high-performance websites and custom software that help ambitious businesses grow in New Zealand and around the world.

Primary CTA: **Start a Project**

Secondary CTA: **View Our Work**

Do not display invented client counts, project counts, testimonials or performance metrics.

### 4.3 Services

Initial services:

- Business websites
- Custom web applications
- SaaS development
- E-commerce development
- Client portals and dashboards
- API integrations
- Website maintenance and support

Each service should have an admin-managed description, slug, image, SEO metadata and display order.

### 4.4 Portfolio

Portfolio entries must support:

- Title
- Slug
- Client or company name
- Project category
- Description
- Business challenge
- Implemented solution
- Technologies
- Featured image
- Gallery images
- Project URL
- Completion date
- Published status
- Featured status
- SEO metadata

### 4.5 Enquiry form

Fields:

- Full name
- Email
- Company name (optional)
- Country
- Service required
- ~~Estimated budget~~ (removed by the product owner on 2026-12-07; see `decisions.md` ADR-029)
- Preferred timeline
- Project description
- Consent acknowledgement

On submission:

1. Validate the form.
2. Apply spam and abuse protection.
3. Save the enquiry as a lead.
4. Send an acknowledgement through Resend.
5. Notify the agency administrator.
6. Display a confirmation message.

Email delivery failures must not silently discard successfully stored enquiries.

---

## 5. Admin Dashboard

### 5.1 Dashboard overview

Display:

- Active projects
- New enquiries
- Qualified leads
- Pending proposals
- Outstanding invoices
- Overdue invoices
- Recent confirmed payments
- Upcoming milestones
- Pending client approvals
- Recent activities
- Staff workload

Financial metrics must preserve currency boundaries.

NZD and USD totals must be reported separately unless an explicit exchange-rate conversion mechanism is introduced.

### 5.2 Navigation

- Dashboard
- Enquiries
- Leads / CRM
- Proposals
- Clients
- Projects
- Tasks
- Invoices
- Payments
- Messages
- Staff
- Portfolio / Content
- Reports
- Settings

---

## 6. CRM and Lead Management

### 6.1 Lead pipeline

Lead stages:

1. New
2. Contacted
3. Qualified
4. Proposal Sent
5. Negotiation
6. Won
7. Lost

Leads may also be archived.

### 6.2 Lead fields

- Contact name
- Email
- Phone
- Company
- Country
- Requested service
- Budget
- Currency
- Project description
- Lead source
- Assigned staff
- Pipeline stage
- Follow-up date
- Notes
- Activity history

### 6.3 CRM functionality

- Kanban-style pipeline.
- Search and filters.
- Lead assignment.
- Follow-up reminders.
- Activity timeline.
- Internal notes.
- Proposal creation.
- Lead conversion.

### 6.4 Lead conversion

When a lead is marked Won:

- Create or link a client organisation.
- Associate the relevant contact.
- Create or link a project.
- Preserve lead history.
- Prevent duplicate conversion.
- Record the conversion event.

---

## 7. Proposals and Quotations

Administrators must be able to create professional proposals containing:

- Client information
- Project title
- Project scope
- Deliverables
- Timeline
- Billing model
- Currency
- Line items
- Milestones
- Payment terms
- Expiry date
- Terms and conditions

Proposal statuses:

- Draft
- Sent
- Viewed
- Accepted
- Rejected
- Expired

Clients must be able to review and accept or reject proposals securely.

Accepted proposals must preserve their agreed commercial terms.

Proposal acceptance must be auditable.

Electronic signatures are not required for Version 1.0 unless separately approved.

---

## 8. Client Management

### 8.1 Client organisations

Store:

- Organisation name
- Billing address
- Country
- Billing email
- Phone
- Tax identifier
- Default currency
- Status
- Notes
- Associated contacts

### 8.2 Client contacts

Support multiple users per client organisation.

Organisation permissions should include:

- Owner
- Project collaborator
- Billing contact

Users may belong to multiple client organisations when explicitly authorised.

### 8.3 Client overview

Administrators can view:

- Client profile
- Contacts
- Projects
- Proposals
- Invoices
- Payments
- Communications
- Files
- Activity history

---

## 9. Project Management

### 9.1 Project fields

- Client organisation
- Project name
- Description
- Project type
- Billing model
- Currency
- Agreed budget
- Start date
- Due date
- Status
- Assigned staff
- Project manager
- Progress

### 9.2 Project statuses

- Draft
- Planning
- Active
- On Hold
- Awaiting Client
- Completed
- Cancelled
- Archived

### 9.3 Project structure

A project contains:

**Project → Phases → Milestones → Tasks**

Milestones may also be linked to billing schedules.

### 9.4 Task management

Tasks support:

- Title
- Description
- Assigned user
- Priority
- Status
- Due date
- Estimated effort
- Actual effort
- Attachments
- Comments
- Activity history

Task statuses:

- To Do
- In Progress
- In Review
- Blocked
- Completed

### 9.5 Time tracking

Staff can:

- Start and stop timers.
- Enter time manually.
- Add descriptions.
- Mark entries billable or non-billable.
- Associate entries with projects and tasks.

Time entries must preserve the applicable billing rate and currency.

Approved billable entries can be included in hourly invoices.

The system must prevent duplicate invoicing of time entries.

### 9.6 Milestone management

Milestones contain:

- Title
- Description
- Due date
- Status
- Deliverables
- Approval requirements
- Billing amount
- Currency

Milestone statuses:

- Pending
- In Progress
- Submitted
- Changes Requested
- Approved
- Completed

Approval events must record the acting user and timestamp.

---

## 10. Client Collaboration Portal

### 10.1 Dashboard

Clients see:

- Active projects
- Project progress
- Upcoming milestones
- Pending approvals
- Recent messages
- Outstanding invoices
- Recent payments

### 10.2 Project conversations

Features:

- Project-based conversations.
- Messages between staff and clients.
- File attachments.
- Realtime message updates.
- Read status.
- Email notifications.
- Internal staff-only discussions.

All message access must be authorised.

### 10.3 Change requests

Clients can submit change requests containing:

- Title
- Description
- Priority
- Attachments

Staff can evaluate:

- Scope impact
- Cost impact
- Timeline impact
- Implementation requirements

Change request statuses:

- Submitted
- Under Review
- Quoted
- Awaiting Approval
- Approved
- Rejected
- In Progress
- Completed

Approved changes may update project budgets, schedules or deliverables.

Changes affecting agreed commercial terms require explicit approval before implementation.

### 10.4 File management

Support:

- Project attachments.
- Deliverable uploads.
- File downloads.
- Client uploads.
- Visibility permissions.
- File categories.
- File version metadata.

Files must be private by default.

---

## 11. Billing and Invoicing

### 11.1 Billing models

Support all three models.

**Fixed-price billing**

A project has an agreed price and can be invoiced in one or multiple instalments.

**Milestone billing**

Invoices are issued according to approved billing milestones.

Example:

- Deposit: 30%
- Development milestone: 40%
- Completion: 30%

Administrators may configure other deposit percentages, including 50%.

**Hourly billing**

Approved billable time entries are converted into invoice line items.

### 11.2 Currency rules

- New Zealand clients default to NZD.
- International clients default to USD.
- Administrators can override the default currency before commercial terms are agreed.
- Every proposal, project billing agreement and invoice has an explicit currency.
- Issued invoice currency is immutable.
- Stripe Checkout uses the invoice currency.
- Reports do not add NZD and USD amounts without a defined conversion.

### 11.3 Invoice fields

- Unique invoice number
- Client organisation
- Project
- Issue date
- Due date
- Currency
- Line items
- Subtotal
- Tax
- Total
- Amount paid
- Outstanding balance
- Status
- Payment instructions

### 11.4 Invoice statuses

- Draft
- Issued
- Partially Paid
- Paid
- Overdue
- Voided

Credit notes and adjustments must be represented separately.

### 11.5 Invoice features

- Create draft invoices.
- Add line items.
- Calculate totals.
- Preview invoices.
- Generate PDFs.
- Issue invoices.
- Email invoices through Resend.
- Track delivery.
- Record partial payments.
- Send payment reminders.
- Download invoices.
- Record credits and adjustments.

Issued invoices must preserve a historical snapshot of their commercial details.

### 11.6 Tax handling

Tax must be configurable and calculated according to applicable requirements.

Do not infer tax treatment from currency alone.

GST and international billing rules must be reviewed before production launch.

---

## 12. Stripe and Payment Processing

### 12.1 Supported payment methods

Version 1.0 supports:

- One-time Stripe payments.
- Manually verified bank transfers.

Subscriptions and recurring automatic payments are outside initial scope.

### 12.2 Stripe workflow

1. Client opens an issued invoice.
2. Client selects Pay Now.
3. Rails validates invoice eligibility and outstanding balance.
4. Rails creates a Stripe Checkout Session.
5. Client completes payment through Stripe.
6. Stripe sends a signed webhook.
7. Rails verifies the signature.
8. Rails processes the event idempotently.
9. The payment is recorded and allocated.
10. Invoice status is recalculated.
11. A receipt is generated.
12. Resend emails the receipt.

Browser success redirects must not be treated as payment confirmation.

### 12.3 Bank transfer workflow

1. Client receives payment instructions.
2. Client completes the transfer externally.
3. Admin verifies funds received.
4. Admin records the payment reference, amount and date.
5. The payment is allocated against the invoice.
6. Invoice status is updated.
7. Receipt is generated.

A client-uploaded payment confirmation must not automatically mark an invoice paid.

### 12.4 Financial requirements

- Integer minor-unit amounts.
- Idempotent webhook processing.
- Unique provider event identifiers.
- Support partial payments.
- Prevent over-allocation.
- Prevent duplicate payment recording.
- Preserve financial audit trails.
- Reconcile payment records with Stripe.
- Handle payment failures and refunds.
- Use transactions for critical state changes.

---

## 13. Receipts and PDF Documents

Generate downloadable PDFs for:

- Proposals
- Invoices
- Payment receipts
- Credit notes

Receipts must contain:

- Receipt number
- Agency details
- Client details
- Payment date
- Payment amount
- Currency
- Payment method
- Payment reference
- Associated invoice information

Receipts are issued only for confirmed payments.

---

## 14. Resend Email Integration

### 14.1 Email templates

- Enquiry acknowledgement
- New lead notification
- Client invitation
- Password reset
- Proposal issued
- Proposal accepted
- Invoice issued
- Payment reminder
- Payment receipt
- Project update
- New project message
- Milestone approval request
- Change request update

### 14.2 Email architecture

Use Action Mailer with Resend through an appropriate supported integration.

Queue transactional emails using Active Job and Solid Queue.

Store:

- Recipient
- Template type
- Associated business record
- Provider message identifier
- Delivery status
- Sent timestamp
- Failure metadata

### 14.3 Email requirements

- Verified sending domain.
- SPF, DKIM and DMARC configuration.
- Responsive HTML templates.
- Plain-text alternatives.
- Background delivery.
- Retry handling.
- Delivery event logging.
- No sensitive credentials in email content.

Inbound email-to-CRM processing is deferred unless explicitly included in a later release.

---

## 15. Content Management System

Administrators can manage:

- Homepage sections
- Services
- Portfolio projects
- Testimonials
- About page content
- FAQs
- Navigation links
- Footer content
- SEO metadata
- Social links
- Contact information

Content must support draft and published states.

Public content should be editable without changing Rails source code.

Use structured content fields rather than arbitrary executable HTML.

---

## 16. Notifications

The platform must support:

- In-app notifications.
- Email notifications.
- Unread notification counts.
- Notification history.
- Notification preferences where applicable.

Notification events include:

- New enquiry.
- Assigned lead.
- New project assignment.
- New client message.
- Milestone submitted.
- Milestone approved.
- Change request submitted.
- Invoice issued.
- Payment received.
- Invoice overdue.

Use Turbo Streams for live notification updates.

---

## 17. Reporting and Analytics

### 17.1 Financial reports

- Revenue by currency.
- Payments received.
- Outstanding invoices.
- Overdue invoices.
- Revenue by client.
- Revenue by project.
- Monthly payment trends.

### 17.2 CRM reports

- Leads by stage.
- Lead sources.
- Conversion rate.
- Won and lost leads.
- Proposal acceptance rate.

### 17.3 Project reports

- Active projects.
- Completed projects.
- Delayed projects.
- Milestone completion.
- Billable hours.
- Project profitability where costs are available.
- Staff workload.

### 17.4 Exports

Support CSV exports for relevant business reports.

PDF reporting may be added after core reporting is implemented.

---

## 18. Database Architecture

Use PostgreSQL with relational constraints, indexes and appropriate transactions.

### 18.1 Identity and access

- users
- sessions
- staff_memberships
- client_organizations
- organization_memberships
- project_memberships

### 18.2 CRM

- leads
- lead_activities
- follow_ups
- proposals
- proposal_items

### 18.3 Projects

- projects
- project_phases
- milestones
- tasks
- time_entries
- change_requests
- change_request_approvals
- milestone_approvals

### 18.4 Collaboration

- conversations
- messages
- project_files
- notifications

### 18.5 Billing

- invoices
- invoice_items
- payments
- payment_allocations
- receipts
- credit_notes
- stripe_webhook_events

### 18.6 CMS

- services
- portfolio_projects
- portfolio_technologies
- testimonials
- pages
- page_sections
- media_assets
- site_settings

### 18.7 Operations

- email_deliveries
- audit_logs

Use Rails Active Storage tables for attachments.

### 18.8 Database rules

- UUID primary keys for business entities.
- Foreign key constraints.
- Unique indexes for invoice and receipt numbers.
- Unique Stripe event IDs.
- Indexed client and project relationships.
- Currency fields for financial records.
- Integer minor units for amounts.
- Audit timestamps.
- Appropriate soft-archive behaviour for operational records.
- No hard deletion of issued financial records.
- Database-level constraints for financial invariants.

Codex must generate a detailed ERD and migration plan before implementing the complete schema.

---

## 19. Rails Application Structure

Recommended structure:

```text
app/
  controllers/
    public/
    admin/
    staff/
    client/
    webhooks/
  models/
  policies/
  services/
    crm/
    projects/
    billing/
    notifications/
  jobs/
  mailers/
  views/
    layouts/
    public/
    admin/
    staff/
    client/
    shared/
  components/
  helpers/
  javascript/
    controllers/

config/
db/
test/
docs/
```

Use namespaced controllers, Pundit policies, service objects and reusable UI components.

Prefer standard Rails routing and conventions.

---

## 20. UI and Design System

### 20.1 Brand colours

| Token | Hex |
|---|---|
| Midnight | #0B1220 |
| Navy | #162338 |
| Teal | #14B8A6 |
| Sky Blue | #38BDF8 |
| Mint | #5EEAD4 |
| Indigo | #6366F1 |
| Slate | #334155 |
| Light Grey | #E2E8F0 |
| Cloud White | #F8FAFC |

### 20.2 Typography

- Headings: Space Grotesk.
- Body: Inter.
- Technical accents: JetBrains Mono.

### 20.3 DaisyUI themes

Create two named themes:

- techdrive-dark
- techdrive-light

Public marketing pages should default to the dark theme.

Admin and client dashboards should default to the light theme.

### 20.4 Reusable components

Create reusable components for:

- Buttons
- Cards
- Badges
- Form fields
- Select inputs
- Textareas
- Modals
- Tables
- Pagination
- Breadcrumbs
- Alerts
- Toasts
- Tabs
- Dropdowns
- Sidebar navigation
- Empty states
- Loading states
- Confirmation dialogs
- File uploads
- Currency displays
- Status indicators

### 20.5 Responsive requirements

Support:

- Mobile
- Tablet
- Desktop

Dashboard navigation must collapse appropriately on smaller screens.

Tables must have usable mobile presentations.

All interactive controls must be keyboard accessible.

---

## 21. Security Requirements

Implement:

- Secure authentication.
- Role-based authorization.
- Organisation-scoped access.
- Project membership authorization.
- CSRF protection.
- Secure session cookies.
- Session expiration and revocation.
- Admin MFA.
- Rate limiting.
- Enquiry spam protection.
- Secure file access.
- Stripe webhook signature verification.
- Idempotent payment processing.
- Audit logging.
- Secrets management.
- Dependency vulnerability checks.
- Automated backups.
- Backup restoration procedures.

Never trust client-submitted IDs or role values without authorization.

Sensitive financial operations must be audited.

---

## 22. Non-Functional Requirements

### Performance

- Optimise database queries.
- Avoid N+1 queries.
- Paginate large datasets.
- Use caching where justified.
- Use background jobs for slow operations.
- Optimise images and uploaded assets.

### Reliability

- Handle failed background jobs.
- Support retryable email delivery.
- Process duplicate webhook events safely.
- Preserve data integrity during concurrent payment processing.

### Accessibility

Target WCAG 2.2 AA.

### Maintainability

- Follow Rails conventions.
- Use consistent naming.
- Keep modules focused.
- Document significant architectural decisions.
- Maintain automated tests.
- Avoid unnecessary abstractions.

### Observability

- Structured application logging.
- Error monitoring.
- Background job monitoring.
- Webhook processing visibility.
- Audit logs for important actions.

---

## 23. Testing Requirements

### Unit tests

Test:

- Model validations.
- Financial calculations.
- Billing logic.
- Lead conversion.
- Project status transitions.
- Approval rules.

### Integration tests

Test:

- Authentication.
- Authorization.
- Enquiry submission.
- Client invitations.
- Project workflows.
- Invoice generation.
- Stripe webhook handling.
- Bank payment verification.
- Email delivery.

### System tests

Test:

- Public enquiry journey.
- Admin lead conversion.
- Staff project management.
- Client collaboration.
- Client invoice payment.
- Responsive navigation.

### Security tests

Verify that:

- Clients cannot access other organisations.
- Staff cannot access unauthorised projects.
- Unauthenticated users cannot access protected resources.
- Duplicate webhooks do not duplicate payments.
- Payment records cannot be manipulated through request parameters.

---

## 24. Development Phases

### Phase 1 — Foundation

- Rails application setup.
- PostgreSQL.
- Tailwind CSS v4.
- DaisyUI themes.
- Hotwire and Stimulus.
- Authentication.
- Authorization.
- Public/admin/client layouts.
- CI and testing setup.

**Deliverable:** Secure application foundation.

### Phase 2 — Public Website and CMS

- Homepage.
- Services.
- About.
- Portfolio.
- Contact form.
- CMS.
- Resend enquiry integration.
- SEO.

**Deliverable:** Public-facing agency website.

### Phase 3 — CRM and Proposals

- Lead pipeline.
- Follow-ups.
- Staff assignments.
- Client management.
- Proposals.
- Lead conversion.

**Deliverable:** Operational sales pipeline.

### Phase 4 — Project Management

- Projects.
- Phases.
- Milestones.
- Tasks.
- Staff assignments.
- Time tracking.
- File management.

**Deliverable:** Internal project management.

### Phase 5 — Client Portal

- Client dashboard.
- Project visibility.
- Messaging.
- File sharing.
- Milestone approvals.
- Change requests.

**Deliverable:** Collaborative client portal.

### Phase 6 — Billing and Payments

- Invoice generation.
- Fixed-price billing.
- Hourly billing.
- Milestone billing.
- Stripe Checkout.
- Stripe webhooks.
- Bank transfers.
- PDF invoices.
- Receipts.
- Payment reminders.

**Deliverable:** Complete billing workflow.

### Phase 7 — Reports and Operations

- Financial reporting.
- CRM reporting.
- Project analytics.
- Staff workload.
- CSV exports.
- Agency settings.

**Deliverable:** Business operations dashboard.

### Phase 8 — Production Readiness

- Security review.
- Accessibility review.
- Performance optimisation.
- End-to-end testing.
- Backup and recovery validation.
- Deployment.
- Monitoring.
- Production documentation.

**Deliverable:** Production-ready TechDrive platform.

---

## 25. Acceptance Criteria

The platform is considered complete when:

1. Visitors can browse the public website and submit enquiries.
2. Enquiries are stored and notifications are sent.
3. Administrators can manage the lead pipeline.
4. Leads can be converted into clients and projects.
5. Administrators can manage staff and permissions.
6. Staff can manage assigned projects.
7. Clients can access their authorised project portal.
8. Clients and staff can exchange messages.
9. Clients can submit and approve change requests.
10. Clients can approve milestones.
11. Staff can track billable time.
12. Administrators can generate fixed-price, hourly and milestone invoices.
13. Clients can pay invoices using Stripe.
14. Administrators can verify bank transfers.
15. Partial payments are supported.
16. Payment records are accurate and auditable.
17. Clients receive receipts for confirmed payments.
18. NZD and USD amounts remain correctly separated.
19. Administrators can edit public website content.
20. Reports display accurate business information.
21. Authorization prevents cross-client data access.
22. Critical workflows have automated tests.
23. The application is responsive and accessible.
24. The production environment supports backups, monitoring and secure secret management.

---

## 26. Out of Scope for Version 1.0

Unless explicitly approved, do not implement:

- Multi-agency SaaS tenancy.
- Automated recurring subscriptions.
- AI-generated proposals.
- AI project management agents.
- Native mobile applications.
- Payroll.
- Full accounting software.
- Automatic bank transaction reconciliation.
- Client-to-client messaging.
- Inbound email-to-CRM synchronisation.
- Automatic currency conversion.
- Third-party marketplace functionality.

---

## 27. Open Decisions

Resolve during project planning:

1. Hosting provider.
2. Final agency domain.
3. Production email domain.
4. File storage provider.
5. PDF generation library.
6. Final proposal acceptance workflow.
7. Detailed GST and international tax treatment.
8. Backup retention policy.
9. Staff permission granularity.
10. Whether hourly billing rates can vary by staff member and project.

Codex must not invent business policies for unresolved decisions.

Use documented assumptions only where they are necessary and reversible.

---

## 28. Codex Engineering Rules

Codex must:

1. Read this PRD before planning or coding.
2. Inspect the existing repository before proposing changes.
3. Follow the selected technology stack.
4. Prefer Rails conventions.
5. Avoid introducing React, Next.js or a separate frontend SPA.
6. Use Tailwind CSS v4 CSS-first configuration.
7. Use DaisyUI theme tokens.
8. Use Hotwire for Rails-native interactivity.
9. Enforce Pundit authorization.
10. Maintain client organisation data isolation.
11. Write automated tests for new functionality.
12. Use database transactions for critical financial operations.
13. Verify Stripe webhook signatures.
14. Ensure webhook processing is idempotent.
15. Never hardcode API secrets.
16. Never fabricate portfolio content or business metrics.
17. Implement one phase at a time.
18. Keep project documentation updated.
19. Run relevant tests and security checks before declaring a phase complete.
20. Record unresolved decisions and blockers explicitly.

**End of PRD — Version 1.0**
