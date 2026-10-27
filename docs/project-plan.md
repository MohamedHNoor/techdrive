# Implementation Plan

Phased implementation roadmap for Nodeva Digital, following PRD §24. Every
phase lists the twelve planning elements (objectives, dependencies,
migrations, models, routes, services and jobs, UI, authorization, tests,
acceptance criteria, deliverables, tasks). Tasks have unique IDs
(`P<phase>-<nn>`) and are listed in dependency order; the checkboxes are the
project's task checklist and are updated as work completes.

Related documents: `architecture.md`, `database-schema.md`,
`authorization.md`, `design-system.md`, `integrations.md`,
`testing-strategy.md`, `deployment.md`, `decisions.md`.

## Status

| Phase | Name | Status | Blocking decisions |
|---|---|---|---|
| P1 | Foundation | Not started | none (all P1 decisions accepted 2026-10-25) |
| P2 | Public website and CMS | Not started | none (ADR-026 accepted 2026-10-27) |
| P3 | CRM and proposals | Not started | OD-05, ADR-020 |
| P4 | Project management | Not started | OD-10 (A-06), OD-04 for production files |
| P5 | Client portal | Not started | none new |
| P6 | Billing and payments | Not started | ADR-015 details, OD-07, OD-14, OD-16, OD-17 |
| P7 | Reports and operations | Not started | OD-18 (profitability) |
| P8 | Production readiness | Not started | OD-01 to OD-04, OD-07, OD-08, OD-12 to OD-15, all go-live items |

## Phase dependency graph

```mermaid
flowchart LR
  P1[P1 Foundation] --> P2[P2 Public site + CMS]
  P1 --> P3[P3 CRM + proposals]
  P2 -->|leads table, mailers, Active Storage| P3
  P3 --> P4[P4 Projects]
  P4 --> P5[P5 Client portal]
  P4 --> P6[P6 Billing]
  P5 -->|portal shell, approvals| P6
  P6 --> P7[P7 Reports]
  P7 --> P8[P8 Production readiness]
  P2 -. staged launch option .-> L[(Public site live)]
```

## Definition of done (every task)

1. Code follows `blueprint/context/coding-standards.md` and the ADRs.
2. Migrations include constraints and indexes from `database-schema.md`.
3. Every new controller action is authorized (Pundit) and covered by a
   request test including a deny case.
4. New logic has unit tests; new journeys covered by the phase's system tests.
5. `bundle exec rspec`, `bin/rubocop`, `bin/brakeman` pass.
6. Docs and this checklist updated.

---

## Phase 1 - Foundation

### 1. Objectives and scope
Secure, tested application skeleton: test framework and CI, UUID keys,
authentication with invitation-only accounts, administrator MFA, staff
roles and permission flags, minimal client organisations and memberships,
Pundit with default deny, three application areas with their layouts and
themes, core UI components, audit logging.

Out of scope: any CMS, CRM, project or billing feature; Active Storage (P2);
email sending through Resend (P2; P1 mail uses file/test delivery).

### 2. Dependencies
- Accepted decisions: ADR-002 (RSpec), ADR-005 (single `Admin::` namespace),
  ADR-006 (partial components), ADR-010 (emailed MFA codes), ADR-019
  (self-hosted fonts), A-04 (four staff flags, all off).
- Local PostgreSQL running; `bin/setup` works.

### 3. Database migrations
`create_users`, `create_sessions` (generator, extended), `create_staff_memberships`,
`create_client_organizations` (minimal), `create_organization_memberships`
(minimal), `create_audit_logs`. All with UUID
primary keys (generator config first).

### 4. Models and associations
- `User`: `has_secure_password`, `has_many :sessions`, `has_one
  :staff_membership`, `has_many :organization_memberships`, `has_many
  :client_organizations, through:`;
  `normalizes :email_address`; token purposes `password_reset`,
  `invitation`; helpers `admin?`, `staff?`, `staff_can?(flag)`,
  `client?`, `active?`; validation that staff and client memberships are
  exclusive (ADR-024).
- `Session`: `belongs_to :user`; expiry helpers (`expired?`), `touch_activity!`;
  MFA code helpers (`issue_mfa_code!`, `verify_mfa_code!`, `mfa_verified?`).
- `Current`: `session`, `user` (generator), `request_id`, `ip_address`.
- `StaffMembership`: role enum, flags, `can_manage_finance` implies
  `can_view_finance`.
- `ClientOrganization`: name, country, default currency (A-03), status enum.
- `OrganizationMembership`: role enum, `billing_contact`, `approver`.
- `AuditLog`: `record!`, read-only after create.

### 5. Controllers and routes
```ruby
resource  :session                                   # generator
resources :passwords, param: :token                  # generator
resources :invitations, only: %i[show update], param: :token
namespace :mfa do
  resource :challenge, only: %i[show create]         # enter emailed code
  resource :code, only: %i[create]                   # resend (rate limited)
end
resource  :account, only: %i[show update]            # profile, password
namespace :account do
  resources :sessions, only: %i[index destroy]       # session list / revoke
end
namespace :admin do
  root "dashboard#show"
  resources :staff_members, only: %i[index new create edit update]  # StaffMembership
  resources :staff_members, only: [] do
    member { patch :deactivate; patch :reactivate }
  end
  get "styleguide", to: "styleguide#show"            # non-production only
end
namespace :client, path: "portal" do
  root "dashboard#show"
end
scope module: :public do
  root "pages#home"
end
get "up" => "rails/health#show", as: :rails_health_check
```
Base controllers: `Public::BaseController`, `Admin::BaseController`,
`Client::BaseController` (architecture §2). The existing `PagesController`
and `pages_helper.rb` are replaced by `Public::PagesController`.

### 6. Services and jobs
- `Authentication` concern (generator) extended: inactivity expiry,
  deactivated users, MFA gate, `after_authentication_url` by actor.
- `Staff::Invite` (create user with random password, membership, send
  invitation), `Invitations::Accept` (set password, mark accepted, sign in).
- `Mfa::SendCode` (generate, store digest on the session, `MfaMailer.code`
  with `deliver_now`), `Mfa::VerifyCode` (expiry, attempt limit, constant-time
  compare, sets `mfa_verified_at`) per ADR-010.
- `SessionCleanupJob` (recurring daily: delete expired sessions).
- Rake task `nodeva:create_admin`.

### 7. UI pages and reusable components
- Pages: sign in, password reset (request and edit), invitation acceptance,
  MFA code challenge (with resend), account profile, active sessions, admin dashboard placeholder, staff list
  and form, portal dashboard placeholder, public home placeholder (dark),
  styleguide.
- Layouts: `public`, `auth`, `admin`, `portal`, `mailer` (design-system §6).
- Components (design-system §7, P1 rows): button, card, badge, status badge,
  field and form builder, select, textarea, checkbox/toggle, alert, toast,
  modal, confirmation dialog, dropdown, sidebar nav, breadcrumbs, empty
  state, loading.
- Stimulus: `toast`, `modal`, `confirm`, `drawer`. Remove `hello_controller.js`.

### 8. Authorization requirements
- `ApplicationPolicy` default deny; `verify_authorized` and
  `verify_policy_scoped` in admin and portal base controllers.
- `Admin::DashboardPolicy` (staff), `StaffMembershipPolicy` (admin only),
  `Client::DashboardPolicy` (client users), `StyleguidePolicy` (staff,
  non-production).
- Admin area requires a session verified with an emailed MFA code for
  administrators; unverified sessions reach only the challenge and sign-out.
- Staff land in `/admin`, clients in `/portal`; each area rejects the other
  actor type.

### 9. Automated tests
- Model: User (normalisation, exclusivity, helpers), Session expiry,
  StaffMembership flag rule, ClientOrganization default currency,
  OrganizationMembership uniqueness, AuditLog read-only, MFA code issue and verify rules.
- Request: sign-in/out, rate limit, deactivated user, password reset generic
  response, invitation accept and expiry and reuse, MFA code sent/verified/
  expired/locked/resent, admin blocked until verified, staff vs client area access,
  staff management admin-only, session revocation, safe return-to redirect.
- Policy: every P1 policy, allow and deny.
- Security: route walk asserting every `/admin` and `/portal` route requires
  authentication.
- System: sign in as admin, read the code from the delivered email, reach the dashboard; responsive drawer on
  375 px for admin and portal; public header navigation on mobile.
- View/component: components render in both themes (styleguide smoke test).

### 10. Acceptance criteria
1. `bundle exec rspec` (including system specs) runs in CI on every pull
   request with PostgreSQL, alongside the existing scans.
2. All application tables use UUID primary keys.
3. The first administrator is created by `bin/rails nodeva:create_admin`;
   there is no public sign-up.
4. Administrators must enter a code emailed to them on every new session
   before using `/admin`; codes expire after 10 minutes, lock after 5 wrong
   attempts and are replaced on resend.
5. Administrators can invite staff, set role and permission flags, and
   deactivate staff (PRD §25.5 foundation).
6. Staff land in `/admin`, client users in `/portal`; each is refused the
   other area; visitors see the dark public layout.
7. Every area supports `nodeva-light` and `nodeva-dark` with a remembered
   site-wide toggle; defaults are dark for public, light for admin and portal
   (ADR-027); fonts are self-hosted; all theme colour pairs pass AA.
8. Core components exist with styleguide previews, keyboard support and
   visible focus.
9. Every admin and portal action is Pundit-authorized (verified by
   `verify_authorized`); unauthenticated requests are redirected.
10. Security events are written to `audit_logs`.

### 11. Deliverables
Secure application foundation (PRD §24 Phase 1), updated CI, updated
`AGENTS.md` Commands (test commands), updated coding standards with the
accepted ADRs, `docs/decisions.md` statuses updated.

### 12. Implementation tasks
- [x] **P1-01** Confirm the P1 decisions (ADR-002, ADR-005, ADR-006, ADR-010, ADR-019, A-04) and record outcomes in `decisions.md` (done 2026-10-25).
- [x] **P1-02** Test framework: replace the bare `rspec` gem with `rspec-rails` and `factory_bot_rails` (development and test group); add `capybara`, `selenium-webdriver` and `webmock` to the test group; run `rails generate rspec:install`; configure `fail_if_no_examples`, time helpers, FactoryBot, Pundit matchers, system specs with headless Chrome, and a smoke spec; add the spec step to `config/ci.rb`; add a `test` job with a PostgreSQL service to `.github/workflows/ci.yml`; record commands in `AGENTS.md`. _Pundit matchers move to P1-10, where Pundit is installed._
- [x] **P1-03** UUID generator config and `ApplicationRecord.implicit_order_column`; `bin/rails db:prepare`; test that a generated model gets a UUID.
- [x] **P1-04** Base configuration: default time zone `Pacific/Auckland`, `en-NZ` date and number formats, production `assume_ssl`/`force_ssl`/`hosts` from `APP_HOST`, Content Security Policy with nonces, Active Record Encryption keys in credentials. _Number formats keep the `en` defaults, which already match NZ._
- [ ] **P1-05** Run the authentication generator; extend users (name, time zone, deactivation, invitation columns) and sessions (`last_active_at`, MFA code columns, `mfa_verified_at`); inactivity and absolute expiry; block deactivated users; generic password reset; tests.
- [ ] **P1-06** `StaffMembership` model and `User` role helpers; `nodeva:create_admin` rake task; development seeds with clearly fictional users on `example.test`.
- [ ] **P1-07** Minimal `ClientOrganization` and `OrganizationMembership`; staff/client exclusivity validation; factories and the shared spec world (testing-strategy §3).
- [x] **P1-08** Self-hosted fonts in `app/assets/fonts/`; `@font-face` and `@theme` tokens in `application.css`; verify Propshaft digests the font URLs in a production asset build.
- [x] **P1-09** `nodeva-dark` and `nodeva-light` daisyUI themes with built-in themes disabled; re-measure contrast for the final values.
- [ ] **P1-10** Pundit: install, `ApplicationPolicy` default deny, `Authorization` concern, error handling (403 admin, 404 portal), base controllers for each namespace, routes and placeholder dashboards; replace `PagesController` with `Public::PagesController`.
- [x] **P1-11** Layouts `public`, `auth`, `admin`, `portal`, `mailer` with shared head, flash toasts, skip link and responsive drawer; theme per layout. _Public layout, shared head, flash and skip link done in feature 3a; auth, admin, portal and mailer layouts in 3b. The portal organisation switcher and policy-filtered sidebar items come with P1-10 and P5._
- [x] **P1-12** `NodevaFormBuilder` and field component with labels, hints, error summary and `aria-describedby`.
- [x] **P1-13** Core components and Stimulus controllers (`toast`, `modal`, `confirm`, `drawer`); remove `hello_controller.js`; admin-only styleguide page in non-production environments.
- [ ] **P1-14** Post-sign-in routing by actor; safe return-to handling; area access rules; tests.
- [ ] **P1-15** `AuditLog` model with `record!`; security events from sessions, passwords, invitations, MFA and staff changes.
- [ ] **P1-16** Administrator MFA by emailed code (ADR-010): `MfaMailer.code`, `Mfa::SendCode`, `Mfa::VerifyCode`, challenge and rate-limited resend, enforcement in `Admin::BaseController`; tests.
- [ ] **P1-17** Staff management (admin only): invite staff with `InvitationMailer.staff_invitation` (file/test delivery in development), invitation acceptance, edit role and flags, deactivate and reactivate (ends sessions); tests.
- [ ] **P1-18** Account area: profile, password change (ends other sessions), session list and revoke; `SessionCleanupJob` in `config/recurring.yml`.
- [ ] **P1-19** Action Cable connection authenticated from the session cookie (foundation for P3 and P5); connection test.
- [ ] **P1-20** Security test harness: route walk for unauthenticated access; policy test helpers; system specs for sign-in with the emailed MFA code and responsive navigation.
- [ ] **P1-21** Update `blueprint/context/coding-standards.md` with the accepted ADRs (namespaces, components, services, money, testing), and `decisions.md` statuses.
- [ ] **P1-22** Phase gate (testing-strategy §7) and Phase 1 summary for review.

---

## Phase 2 - Public Website and CMS

### 1. Objectives and scope
The public marketing site (PRD §4) with every page and section editable in a
structured CMS (PRD §15), the enquiry form stored as leads with Resend
emails, SEO basics. No content is invented: seeded records are empty drafts
and sections without published content are hidden.

### 2. Dependencies
P1 complete. ADR-026 (Action Text for CMS rich text) accepted. Launch is all at once
after P8 (OD-11), so real sends, the domain and real content are P8 items.

### 3. Database migrations
`active_storage:install`; `create_site_settings`, `create_pages`,
`create_media_assets`, `create_page_sections`, `create_navigation_links`,
`create_services`, `create_portfolio_projects`, `create_portfolio_images`,
`create_portfolio_technologies`, `create_testimonials`, `create_faqs`,
`create_leads` (P2 columns), `create_email_deliveries`.

### 4. Models and associations
`SiteSetting` (singleton accessor `SiteSetting.current`), `Page has_many
:page_sections`, `PageSection belongs_to :page, :media_asset` with per-kind
validation of `items`, `NavigationLink`, `MediaAsset has_one_attached :file`,
`Service has_one_attached :image`, `PortfolioProject has_one_attached
:featured_image, has_many :portfolio_images, :portfolio_technologies,
:testimonials`, `PortfolioImage`, `PortfolioTechnology`, `Testimonial`
(publish requires permission), `Faq`, `Lead` (P2 subset, `belongs_to
:service, optional`), `EmailDelivery` (polymorphic record).
Shared concern `Publishable` (status enum, `published` scope,
`publish!`/`unpublish!`, `published_at`), `Sluggable` (parameterized,
unique, editable), `Positionable` (ordering helpers).

### 5. Controllers and routes
```ruby
scope module: :public do
  root "pages#home"
  get "about", "process", "pricing", "privacy", "terms", to: "pages#show"   # by slug
  resources :services, only: %i[index show], param: :slug
  resources :portfolio, only: %i[index show], param: :slug, controller: "portfolio_projects"
  resource  :contact, only: %i[show], controller: "enquiries", action: :new
  resources :enquiries, only: %i[create]
  get "enquiries/thanks", to: "enquiries#thanks"
  get "sitemap.xml", to: "sitemaps#show", defaults: { format: :xml }
end
namespace :admin do
  resource  :site_settings, only: %i[edit update]
  resources :pages, only: %i[index edit update] do
    resources :sections, controller: "page_sections", except: %i[index show]
  end
  resources :navigation_links, :media_assets, :services, :faqs, :testimonials
  resources :portfolio_projects do
    resources :images, controller: "portfolio_images", only: %i[create update destroy]
  end
  resources :enquiries, only: %i[index show]          # leads with stage new, read-only until P3
  resources :email_deliveries, only: %i[index show]   # admin only
  resources :publications, only: %i[create destroy]   # publish/unpublish any Publishable (or member routes)
end
```
Admin draft preview: public controllers render drafts when `?preview=1` and
the signed-in user has `can_manage_content`.

### 6. Services and jobs
- `CmsRichText` model concern (`has_rich_text` with no attachments allowed, ADR-026).
- `Enquiries::Submit` (spam checks, create lead, enqueue mail after commit).
- Mailer concern `TracksDelivery` (creates `email_deliveries`, marks sent,
  stores provider ID); `EnquiryMailer.acknowledgement`,
  `EnquiryMailer.new_lead_notification`.
- Resend initializer and production delivery method.

### 7. UI pages and reusable components
- Public: Home (sections in PRD §4.2 order), About, Services index and show,
  Portfolio index and case study, Process, Pricing, Contact (enquiry form),
  thanks page, Privacy, Terms, 404 styled for the dark theme.
- Admin: Content area (pages and section editors per kind, services,
  portfolio with gallery and technologies, testimonials with permission
  confirmation, FAQs, navigation, media library, site settings), Enquiries
  list (new leads), Email log.
- Components added: image with variants (`<picture>` helper), section
  renderers per kind, public cards, enquiry form, publish toggle.
- Stimulus: `enquiry-form`.

### 8. Authorization requirements
- Public controllers: no authentication; only published records (drafts 404
  except authorized preview).
- `ContentPolicy` (headless) and per-model policies: `can_manage_content` or
  admin.
- `Admin::EnquiryPolicy`: admin or `can_manage_leads`.
- `EmailDeliveryPolicy`: admin only.
- Enquiry params permit only form fields; `source`, `stage` and assignment
  are set by the service.

### 9. Automated tests
- Model: publishable rules, slugs, testimonial permission check (model and
  DB), page section item validation per kind, lead validations, delivery log.
- Service: enquiry submit (honeypot, timing, consent, rate limit), mail
  enqueued after commit, mail failure keeps the lead.
- Request: public pages show only published content; drafts 404; preview
  only for content managers; admin content CRUD and policy denies; sitemap
  lists only published records.
- Mailer: both enquiry emails, text parts, no secrets, delivery rows.
- System: public enquiry journey; axe checks on home, services, portfolio,
  case study, contact; mobile navigation.

### 10. Acceptance criteria
1. Every page in PRD §4.1 exists and renders in the dark theme on mobile,
   tablet and desktop.
2. The homepage sections follow PRD §4.2 and each is editable without code;
   sections with no published content are hidden; nothing is invented.
3. Services and portfolio entries support all PRD §4.3 and §4.4 fields
   including SEO metadata, ordering, featured and published states.
4. Testimonials cannot be published without recorded client permission.
5. Submitting the enquiry form validates input, applies spam protection,
   stores a lead, sends the acknowledgement and admin notification through
   the mailer pipeline, and shows a confirmation (PRD §25.1, §25.2).
6. An email failure leaves the lead stored and the failure visible in the
   email log.
7. Pages have titles, descriptions, canonical URLs, Open Graph tags; the
   sitemap and robots file are correct.
8. Accessibility checks pass on the public journey.

### 11. Deliverables
Public-facing agency website and CMS (PRD §24 Phase 2); email pipeline ready
for later phases.

### 12. Implementation tasks
- [ ] **P2-01** ADR-026 accepted (Action Text); install Active Storage with UUID keys; configure `local` and `local_public` services.
- [ ] **P2-02** Shared concerns `Publishable`, `Sluggable`, `Positionable` with tests.
- [ ] **P2-03** Action Text with Trix (uploads off, `<h2>` heading, both themes) and the `CmsRichText` concern; tests including XSS payloads.
- [ ] **P2-04** `SiteSetting` singleton, admin settings form, `ContentPolicy`.
- [ ] **P2-05** `MediaAsset` library with alt text rules and image validation.
- [ ] **P2-06** `Page` and `PageSection` with per-kind editors; seeded system pages as empty drafts.
- [ ] **P2-07** `NavigationLink` admin and header/footer rendering.
- [ ] **P2-08** `Service` admin CRUD, public index and show; seven PRD services seeded as empty drafts.
- [ ] **P2-09** Portfolio admin (featured image, gallery with alt text, technologies), public index and case study pages.
- [ ] **P2-10** Testimonials admin with permission confirmation; DB check constraint; public rendering.
- [ ] **P2-11** FAQs admin and public rendering.
- [ ] **P2-12** Homepage assembled from sections, services, featured portfolio, testimonials and FAQs, with hidden empty sections and the PRD hero layout.
- [ ] **P2-13** About, Process, Pricing, Privacy, Terms pages from the CMS; unpublished pages 404; admin warning when legal pages are unpublished.
- [ ] **P2-14** `leads` table (P2 columns) and enquiry form with honeypot, timing check, consent, country and service selects, `rate_limit`.
- [ ] **P2-15** Resend setup (`resend` gem, production delivery method, file delivery in development), `ApplicationMailer` defaults, `TracksDelivery` concern and `email_deliveries`.
- [ ] **P2-16** `EnquiryMailer` acknowledgement and new-lead notification with HTML and text parts; retry and failure handling.
- [ ] **P2-17** Admin enquiries list and detail (read-only), email delivery log (admin only).
- [ ] **P2-18** SEO: meta tag helper, canonical URLs from `APP_HOST`, Open Graph, `sitemap.xml`, `robots.txt`, Organization JSON-LD; draft preview for content managers.
- [ ] **P2-19** Image variants, lazy loading, `<picture>` helper; page caching where measured.
- [ ] **P2-20** axe helper for system specs; system spec for the enquiry journey.
- [ ] **P2-21** Phase gate and Phase 2 summary.

Staged-launch tasks: **not applicable** (OD-11 resolved as all-at-once launch after P8). Kept for reference only:
- [ ] **P2-L1** Decide OD-01, OD-02, OD-03 and OD-04 (public bucket only).
- [ ] **P2-L2** Production configuration, secrets and Kamal (or Render) setup for the public site; admin area reachable for content editing; portal routes not mounted.
- [ ] **P2-L3** Resend domain verification with SPF, DKIM, DMARC.
- [ ] **P2-L4** Backups, uptime check and error reporting basics (subset of P8-05 to P8-10).
- [ ] **P2-L5** Publish real content (OD-12, OD-13) and go live.

---

## Phase 3 - CRM and Proposals

### 1. Objectives and scope
Operational sales pipeline: full lead management with Kanban, assignment,
follow-ups and activity timeline; client organisations and contacts with
client invitations; proposals with line items and milestone schedules,
numbered issue, PDF, secure acceptance; lead conversion into client
organisations; in-app notifications.

Project creation during conversion arrives in P4 (the `projects` table is a
P4 table); in P3, conversion creates or links the organisation and contact
and records the accepted proposal for the project step.

### 2. Dependencies
P1, P2 (leads, mailers, Active Storage). Decisions: OD-05/ADR-016 (Prawn),
ADR-020 (Pagy), A-03, A-05, A-08. OD-06 resolved: signed-link click-to-accept.

### 3. Database migrations
`complete_client_organizations`, `complete_organization_memberships`,
`extend_leads_for_crm`, `create_lead_activities`, `create_follow_ups`,
`create_document_sequences`, `create_proposals`, `create_proposal_items`,
`create_proposal_milestones`, `create_proposal_acceptances`,
`create_notifications`.

### 4. Models and associations
`Lead` (stage transitions, `assigned_to`, `has_many :lead_activities,
:follow_ups, :proposals`, `belongs_to :client_organization, optional`),
`LeadActivity`, `FollowUp`, `ClientOrganization` (complete, `has_many
:organization_memberships, :users, :proposals, :leads`),
`OrganizationMembership` (complete), `DocumentSequence.next!(type, year)`,
`Proposal` (`has_many :proposal_items, :proposal_milestones`, `has_one
:proposal_acceptance`, `belongs_to :lead/:client_organization, optional`,
`revision_of`), `ProposalItem`, `ProposalMilestone`, `ProposalAcceptance`,
`Notification`.
Value helpers: `Money` formatting helper `money(cents, currency)`,
`Currency.default_for(country)`, `Rounding.half_up`.

### 5. Controllers and routes
```ruby
namespace :admin do
  resources :leads do
    collection { get :pipeline }                       # Kanban
    member { patch :move; patch :assign; patch :archive; patch :mark_lost }
    resources :activities, only: %i[create], controller: "lead_activities"
    resources :follow_ups, only: %i[create update]
    resource  :conversion, only: %i[new create], controller: "lead_conversions"
  end
  resources :follow_ups, only: %i[index]                # my follow-ups
  resources :client_organizations do
    resources :memberships, controller: "organization_memberships", only: %i[new create edit update destroy]
    member { post :resend_invitation }
  end
  resources :proposals do
    member { post :issue; post :revise; get :pdf }
  end
  resources :notifications, only: %i[index] do
    member { patch :read }; collection { patch :read_all }
  end
end
resources :proposal_reviews, only: %i[show], param: :token do   # signed link, auth layout
  resource :decision, only: %i[create], controller: "proposal_decisions"
end
```

### 6. Services and jobs
`Crm::StageChange`, `Crm::Assignment`, `Crm::LeadConversion` (architecture
§6.2), `Clients::Invite` (existing user gets membership; new user gets
invitation), `Documents::NumberAllocator`, `Crm::ProposalIssuance`,
`Crm::ProposalAcceptance`, `Crm::ProposalRevision`,
`Notifications::Notifier` (in-app row plus Turbo Stream plus optional
email), `ProposalPdf`, `GenerateDocumentPdfJob`, `FollowUpReminderJob`,
`ProposalExpiryJob`, mailers `InvitationMailer.client_invitation`,
`ProposalMailer.issued/accepted`, `CrmMailer.follow_up_reminder`.

### 7. UI pages and reusable components
Lead list (search, filters by stage/assignee/source/date, pagination), lead
detail (contact, enquiry, activity timeline, notes, follow-ups, proposals),
Kanban pipeline, my follow-ups, client organisation list and overview (tabs:
profile, contacts, proposals; projects/invoices/files tabs filled in later
phases), proposal builder (items, milestones with percentage helper, tax,
totals preview, terms), proposal preview and PDF, proposal review page for
recipients (accept/reject), notifications page and bell, admin dashboard v1.
Components: table, pagination, tabs, timeline, amount, kanban, notification
bell. Stimulus: `kanban`, `line-items`, `copy`.

### 8. Authorization requirements
`LeadPolicy` (assigned or `can_manage_leads`), `ClientOrganizationPolicy`,
`OrganizationMembershipPolicy`, `ProposalPolicy` (`can_manage_leads`),
`NotificationPolicy` (own only). Proposal review access by signed token only
(OD-06), token invalidated when the proposal leaves `sent`/`viewed`.
Conversion requires `can_manage_leads`.

### 9. Automated tests
Stage transitions and activities; assignment notifications; follow-up
reminder idempotency; client invitation (new and existing user, expiry);
document numbering including a concurrent test; proposal totals, tax and
milestone rounding (30/40/30 and 50/50 on odd totals); issue freezes snapshot
and digest; acceptance happy path, expired, already decided, tampered
digest, token reuse; rejection; conversion idempotency including concurrent
attempts; notification scoping; policy tests; system test: admin moves a
lead through the pipeline (drag and keyboard) and converts it.

### 10. Acceptance criteria
1. Administrators and permitted staff manage leads through all PRD §6.1
   stages with Kanban, search, filters, assignment, notes, follow-ups and an
   activity timeline (PRD §25.3).
2. Follow-up reminders reach the assigned user once.
3. Client organisations with multiple contacts and owner/collaborator roles
   plus billing and approver flags can be created; contacts are invited by
   email.
4. Proposals with all PRD §7 fields can be drafted, issued with a unique
   number, downloaded as PDF and emailed.
5. Recipients can accept or reject securely; the decision records identity,
   time, IP and the exact terms digest; accepted terms never change.
6. Converting a won lead creates or links an organisation and contact once
   only and preserves lead history (project step completed in P4).
7. In-app notifications appear live with an unread count.

### 11. Deliverables
Operational sales pipeline (PRD §24 Phase 3).

### 12. Implementation tasks
- [ ] **P3-01** Confirm OD-05 and ADR-020; add `pagy`; table, pagination, tabs, timeline and amount components; `money` helper and rounding utilities with tests.
- [ ] **P3-02** Complete `client_organizations` and `organization_memberships`; admin CRUD and organisation overview page.
- [ ] **P3-03** Client invitations (`Clients::Invite`, `InvitationMailer.client_invitation`, acceptance into `/portal`); resend invitation.
- [ ] **P3-04** Extend `leads` for CRM; `LeadPolicy`; lead list with search, filters and pagination.
- [ ] **P3-05** Lead detail with activity timeline and internal notes.
- [ ] **P3-06** Kanban pipeline with drag and drop plus keyboard stage select; stage changes logged; lost reason; archive.
- [ ] **P3-07** `notifications` table, `Notifications::Notifier`, live bell with unread count; `enquiry.received` (backfills P2 enquiries) and `lead.assigned` events.
- [ ] **P3-08** Follow-ups, my follow-ups page, `FollowUpReminderJob`, `CrmMailer.follow_up_reminder`.
- [ ] **P3-09** `document_sequences` and `Documents::NumberAllocator` with a concurrency test.
- [ ] **P3-10** Proposal model, items and milestones; builder UI with `line-items` controller; server-side totals, tax and percentage schedules.
- [ ] **P3-11** Prawn setup, `ProposalPdf` from snapshot, `GenerateDocumentPdfJob`, authorized PDF download.
- [ ] **P3-12** `Crm::ProposalIssuance`: number, snapshot, digest, PDF, `ProposalMailer.issued`.
- [ ] **P3-13** Proposal review by signed token: viewed tracking, accept/reject with identity capture, `Crm::ProposalAcceptance`, staff notification, `ProposalMailer.accepted`, `ProposalExpiryJob`.
- [ ] **P3-14** Proposal revisions (new draft linked by `revision_of_id`; the old one stays as issued history).
- [ ] **P3-15** `Crm::LeadConversion` (organisation and contact), conversion UI, lead activity and audit entries.
- [ ] **P3-16** Admin dashboard v1: new enquiries, qualified leads, pending proposals, follow-ups due, recent activity.
- [ ] **P3-17** Policy, request, concurrency and system tests for the phase.
- [ ] **P3-18** Phase gate and Phase 3 summary.

---

## Phase 4 - Project Management

### 1. Objectives and scope
Internal project delivery: projects with phases, milestones and tasks; staff
assignment; time tracking with approval and rate snapshots; private project
files with versions and visibility; project creation from lead conversion;
project activity and staff workload.

### 2. Dependencies
P3. Decisions: OD-10 (A-06 rates), A-07 (time approval). Production file
storage (OD-04) needed before files hold real client data.

### 3. Database migrations
`create_projects` (with unique `(id, currency)`), `create_project_memberships`,
`add_project_to_leads`, `add_project_to_audit_logs`, `create_project_phases`,
`create_milestones`, `create_tasks`, `create_task_comments`,
`create_time_entries` (partial unique running timer), `create_project_files`.

### 4. Models and associations
`Project` (`belongs_to :client_organization, :project_manager, :proposal`;
`has_many :project_memberships, :users, :project_phases, :milestones, :tasks,
:time_entries, :project_files`; status transitions; suggested progress from
milestones), `ProjectMembership`, `ProjectPhase`, `Milestone` (transitions
up to `submitted`; approval in P5), `Task` (transitions; `actual_minutes`
recalculation), `TaskComment`, `TimeEntry` (timer start/stop, submit,
approve with rate snapshot), `ProjectFile` (versions, visibility).

### 5. Controllers and routes
```ruby
namespace :admin do
  resources :projects do
    resources :memberships, controller: "project_memberships", only: %i[create update destroy]
    resources :phases, controller: "project_phases", except: %i[index show]
    resources :milestones, except: %i[index] do
      member { patch :start; patch :submit; patch :complete }
    end
    resources :tasks do
      resources :comments, controller: "task_comments", only: %i[create]
      member { patch :move }
    end
    resources :files, controller: "project_files", only: %i[index new create show update] do
      member { get :download; post :new_version }
    end
    resources :time_entries, only: %i[index]
    get :activity
  end
  resources :tasks, only: %i[index]                     # my tasks across projects
  resources :time_entries, only: %i[index new create edit update destroy] do
    collection { post :start; patch :stop }
    member { patch :submit }
  end
  resources :time_approvals, only: %i[index update]     # PM/admin
  get "workload", to: "workload#show"
end
```

### 6. Services and jobs
`Crm::LeadConversion` extended with project creation (copies billing model,
currency, budget and milestone schedule from the accepted proposal),
`Projects::StaffAssignment` (notification `project.assigned`),
`Projects::TimeEntryApproval` (rate resolution A-06, snapshot),
`Files::Download` (authorized short-lived URL, ADR-017), upload validators.

### 7. UI pages and reusable components
Project list (filters by status, client, manager), project overview
(summary, team, phases and milestones, progress), milestone form (billing
fields visible to finance users), task list and board, task detail with
comments and attachments, my tasks, time tracker (running timer in top bar),
timesheet, time approvals, files with versions and visibility toggle,
project activity, workload page. Components: file upload, progress.
Stimulus: `timer`, `direct-upload`.

### 8. Authorization requirements
`ProjectPolicy` (admin all; staff by membership; PM edits), `MilestonePolicy`
(billing fields need `can_manage_finance`), `TaskPolicy`, `TimeEntryPolicy`
(own entries; approval by PM/admin), `ProjectFilePolicy` (members; client
visibility toggle by staff), membership changes admin only. Files only via
authorized download (ADR-017).

### 9. Automated tests
Project, milestone, task and time-entry transitions; one running timer per
user (DB constraint test); rate resolution and snapshot; `actual_minutes`
recalculation; conversion creates the project once with proposal terms;
file versioning and visibility; download authorization and no private blob
URLs in HTML; upload type and size validation; staff without membership
denied everywhere (request tests); system test: staff creates tasks, runs the
timer, submits time and a milestone.

### 10. Acceptance criteria
1. Administrators create projects with all PRD §9.1 fields, assign staff and
   a project manager; staff see only assigned projects (PRD §25.6).
2. Project -> phases -> milestones -> tasks structure with PRD statuses and
   transitions.
3. Staff track time with timers or manual entries, billable or not; approved
   entries keep their rate and currency (PRD §25.11).
4. Project files are private by default, versioned, categorised and served
   only through authorized downloads.
5. Leads convert into clients and projects (PRD §25.4 complete).

### 11. Deliverables
Internal project management (PRD §24 Phase 4).

### 12. Implementation tasks
- [ ] **P4-01** Confirm OD-10 / A-06 and A-07; `projects` and `project_memberships` with composite currency key; `ProjectPolicy`; project list and overview.
- [ ] **P4-02** Extend `Crm::LeadConversion` to create or link the project from accepted proposal terms; `add_project_to_leads`.
- [ ] **P4-03** Staff assignment and project manager; `project.assigned` notifications; `add_project_to_audit_logs`.
- [ ] **P4-04** Phases and milestones CRUD with ordering and transitions up to `submitted`; finance-gated billing fields.
- [ ] **P4-05** Tasks: list, board with `move`, detail, comments, attachments; my tasks.
- [ ] **P4-06** Time entries: timer start/stop (one running per user), manual entry, submit; timesheet.
- [ ] **P4-07** Time approvals with rate resolution and snapshot.
- [ ] **P4-08** Private storage configuration (production service per OD-04 when decided); `Files::Download`; upload validation rules.
- [ ] **P4-09** Project files with categories, visibility and versions.
- [ ] **P4-10** Project activity timeline from `audit_logs` and the workload page (tasks and hours per staff member).
- [ ] **P4-11** Decide whether to disable default Active Storage routes for private files; implement the chosen protection and its tests.
- [ ] **P4-12** Policy, request and system tests for the phase.
- [ ] **P4-13** Phase gate and Phase 4 summary.

---

## Phase 5 - Client Portal

### 1. Objectives and scope
The collaborative client portal: dashboard, project visibility, realtime
project conversations (client and internal staff-only), file sharing,
milestone approvals, change requests with quoted approvals, organisation
user management for owners, notification preferences and portal account
settings.

### 2. Dependencies
P4. No new open decisions. Staging environment recommended before clients
use it (deployment §3).

### 3. Database migrations
`create_conversations`, `create_messages`, `create_conversation_reads`,
`create_milestone_approvals`, `create_change_requests`,
`create_change_request_approvals`, `create_notification_preferences`.

### 4. Models and associations
`Conversation` (`belongs_to :project`; kind client/internal; `has_many
:messages, :conversation_reads`), `Message` (`has_many_attached
:attachments`, broadcasts after create), `ConversationRead`,
`MilestoneApproval`, `ChangeRequest` (transitions, quote versions),
`ChangeRequestApproval`, `NotificationPreference`. `Milestone` gains
`approve`/`request_changes` transitions.

### 5. Controllers and routes
```ruby
namespace :client, path: "portal" do
  root "dashboard#show"
  resources :projects, only: %i[index show] do
    resources :conversations, only: %i[index show] do
      resources :messages, only: %i[create]
    end
    resources :files, controller: "project_files", only: %i[index create show] do
      member { get :download }
    end
    resources :milestones, only: %i[show] do
      resource :approval, only: %i[create], controller: "milestone_approvals"
    end
    resources :change_requests, only: %i[index new create show] do
      resource :decision, only: %i[create], controller: "change_request_decisions"
    end
  end
  resources :organization_members, only: %i[index new create edit update destroy]   # owners
  resource  :profile, only: %i[show update]
  resource  :notification_preferences, only: %i[edit update]
end
namespace :admin do
  resources :projects do
    resources :conversations, only: %i[index show new create] do
      resources :messages, only: %i[create]
    end
    resources :change_requests, only: %i[index show update] do
      member { patch :review; patch :quote; patch :start; patch :complete; patch :apply_changes }
    end
  end
  resources :messages, only: %i[index]                  # inbox across assigned projects
end
```

### 6. Services and jobs
`Projects::MilestoneApproval` (architecture §6.4), `Projects::ChangeRequestQuote`,
`Projects::ChangeRequestDecision`, `Projects::ApplyChangeRequest` (explicit
staff action updating budget, due date or scope, audited; commercial changes
require an approved decision first), `Messaging::PostMessage` (broadcast to
the right stream), `MessageEmailNotificationJob` (sends after 10 minutes only
if the recipient has not read it, respecting preferences), mailers
`ProjectMailer.update/new_message/milestone_approval_request/change_request_update`.

### 7. UI pages and reusable components
Portal dashboard (active projects, progress, upcoming milestones, pending
approvals, recent messages), project page (progress, milestones, client
files, client-visible activity), conversation view (chat, attachments, read
status), milestone review page with approve/request-changes, change request
form and detail with quote decision, organisation members page (owners),
profile, notification preferences. Admin: conversations per project (client
and internal tabs), messages inbox, change request review and quote screens.
Components: chat message. Stimulus: `chat`.

### 8. Authorization requirements
Portal policies per `authorization.md` §3.2: owners see all organisation
projects, collaborators only member projects; approvals need owner or
approver; organisation member management owners only; internal
conversations never visible to clients (scope and stream separation); client
file uploads land with `visibility = client`. Staff side: project members.

### 9. Automated tests
Approval rules (who, when, one per round), change-request quote versions and
decisions, apply-changes audit, message broadcasting to the correct streams
(internal never to client streams), read status, delayed email skip when
read, notification preferences, organisation member management limits,
isolation suite across every portal route (two organisations), parameter
tampering, system test: client collaboration journey with two browser
sessions (staff sees the client message live).

### 10. Acceptance criteria
1. Clients see only their authorised projects with progress and milestones
   (PRD §25.7, §25.21).
2. Clients and staff exchange messages with attachments in real time; staff
   have internal conversations invisible to clients (PRD §25.8).
3. Clients approve milestones or request changes; each decision records user
   and time (PRD §25.10).
4. Clients submit change requests; staff quote them; clients approve or
   reject; commercial changes are applied only after approval (PRD §25.9).
5. Clients upload and download files they are allowed to see.
6. Owners manage organisation users and their billing/approver flags.

### 11. Deliverables
Collaborative client portal (PRD §24 Phase 5).

### 12. Implementation tasks
- [ ] **P5-01** Portal dashboard and project pages with client-scoped policies.
- [ ] **P5-02** Client-visible activity timeline (`visibility = client`).
- [ ] **P5-03** Conversations, messages and read status (client and internal kinds); realtime broadcasting with separate streams.
- [ ] **P5-04** Message attachments and the admin messages inbox.
- [ ] **P5-05** `MessageEmailNotificationJob` and `ProjectMailer.new_message`; notification preferences page.
- [ ] **P5-06** Milestone submission emails, client approval UI, `Projects::MilestoneApproval`, `milestone.submitted` and `milestone.approved` notifications.
- [ ] **P5-07** Change requests: client submission, staff review and quote, client decision, apply-changes action, notifications and emails.
- [ ] **P5-08** Portal file list, upload and authorized download.
- [ ] **P5-09** Organisation member management for owners (invite, flags, remove).
- [ ] **P5-10** Portal profile, password and sessions.
- [ ] **P5-11** Isolation and tampering test suite across all portal routes; system test for client collaboration.
- [ ] **P5-12** Phase gate and Phase 5 summary.

---

## Phase 6 - Billing and Payments

### 1. Objectives and scope
Complete billing: invoices for fixed-price instalments, approved billable
milestones and approved billable time; numbered issue with snapshots, PDFs and
email; voiding and credit notes; bank transfer recording; Stripe Checkout
payments confirmed by idempotent webhooks; receipts; refunds; overdue status
and reminders; reconciliation. Currencies never mix.

### 2. Dependencies
P4 (milestones, time), P5 (portal shell). Decisions: ADR-015 details (full
outstanding only, card only, unallocated excess), OD-07 tax defaults (needed
before real invoices; tax is configurable regardless), OD-14 agency details,
OD-16 bank accounts, OD-17 refund policy. Stripe test account and
`stripe` CLI for development.

### 3. Database migrations
`add_billing_settings_to_site_settings`, `create_invoices` (generated
`outstanding_cents`, checks, unique `(id, currency)`), `create_invoice_items`,
`add_invoice_item_to_milestones`, `add_invoice_item_to_time_entries`,
`create_payments` (unique `(method, provider_reference)`, unique `(id,
currency)`), `create_payment_allocations` (composite FKs), `create_refunds`,
`create_receipts`, `create_credit_notes`, `create_stripe_webhook_events`.

### 4. Models and associations
`Invoice` (`belongs_to :client_organization, :project`; `has_many
:invoice_items, :payment_allocations, :payments (through), :credit_notes`;
status derivation; immutability after issue), `InvoiceItem` (tax per line),
`Payment` (`has_many :payment_allocations, :refunds`, `has_one :receipt`),
`PaymentAllocation`, `Receipt`, `CreditNote`, `Refund`, `StripeWebhookEvent`.
`Milestone` and `TimeEntry` gain `belongs_to :invoice_item, optional`.

### 5. Controllers and routes
```ruby
namespace :admin do
  resources :invoices do
    member { post :issue; post :void; get :pdf; post :send_reminder }
    resources :items, controller: "invoice_items", only: %i[create update destroy]
    resources :credit_notes, only: %i[new create]
    collection { get :unbilled }                        # approved milestones and time not yet invoiced
  end
  resources :credit_notes, only: %i[index show] do
    member { post :issue; get :pdf }
  end
  resources :payments, only: %i[index show new create] do   # bank transfers
    resources :allocations, only: %i[create], controller: "payment_allocations"
    resources :refunds, only: %i[new create]
  end
  resources :receipts, only: %i[show] do
    member { get :pdf }
  end
  resources :stripe_events, only: %i[index show] do
    member { post :retry }
  end
  resource :billing_settings, only: %i[edit update]
end
namespace :client, path: "portal" do
  resources :invoices, only: %i[index show] do
    member { get :pdf }
    resource :checkout, only: %i[create], controller: "invoice_checkouts"
    resources :payment_proofs, only: %i[create]
  end
  resources :payments, only: %i[index]
  resources :receipts, only: %i[show] do
    member { get :pdf }
  end
end
namespace :webhooks do
  resource :stripe, only: %i[create], controller: "stripe"
end
```

### 6. Services and jobs
`Billing::InvoiceBuilder` (fixed instalment, from milestones, from time
entries, adjustments; claims source records), `Billing::InvoiceRecalculation`,
`Billing::InvoiceIssuance`, `Billing::InvoiceVoid` (releases claims; refuses
when allocations exist unless credited), `Billing::CreditNoteIssuance`,
`Billing::PaymentRecorder`, `Billing::ReceiptIssuance`,
`Billing::StripeCheckout`, `Billing::StripeEventProcessor`,
`Billing::RefundRecorder`, PDFs `InvoicePdf`, `ReceiptPdf`, `CreditNotePdf`;
jobs `StripeEventJob`, `InvoiceOverdueJob`, `PaymentReminderJob`,
`StripeReconciliationJob`; `BillingMailer` actions. Boot guard for Stripe key
mode.

### 7. UI pages and reusable components
Admin: invoice list (filters by status, currency, client; totals per
currency), unbilled work page, invoice builder and preview, invoice detail
(items, allocations, credit notes, delivery status, reminders), credit note
form, payments list and bank transfer form, "needs attention" (unallocated
payments, failed webhooks), Stripe events list, billing settings. Portal:
invoices list and detail with Pay Now, payment confirmation page (live
status), payments history, receipts, payment proof upload; dashboard widgets
for outstanding invoices and recent payments. Admin dashboard financial
widgets (per currency).

### 8. Authorization requirements
`InvoicePolicy`, `PaymentPolicy`, `ReceiptPolicy`, `CreditNotePolicy`: read
with `can_view_finance`, write with `can_manage_finance`, admin all.
`BillingSettingsPolicy` admin only. Portal: owners and billing contacts only
(`Client::InvoicePolicy`, `pay?`). Webhooks: signature only. No financial
field is permitted from portal params; checkout amount always comes from the
invoice.

### 9. Automated tests
Money and tax maths; status derivation; immutability after issue; claims
prevent double billing; void releases claims; credit note limits; check
constraints (over-payment, cross-currency allocation rejected by the DB);
numbering; snapshots and PDF from snapshot; Stripe session parameters
(currency, minor units, metadata); webhook signature valid/invalid,
duplicates, out-of-order events, livemode mismatch, refund flow, unallocated
excess; bank transfer duplicate reference; reminders sent once per offset;
overdue job guard; reconciliation mismatch reporting; concurrency tests
(architecture §8.3); policy and tampering tests; system test: client pays an
invoice (Stripe stubbed, webhook simulated) and sees it paid with a receipt.

### 10. Acceptance criteria
1. Administrators generate fixed-price, hourly and milestone invoices; time
   entries and milestones cannot be invoiced twice (PRD §25.12).
2. Issued invoices are numbered, immutable, emailed and downloadable as PDF.
3. Clients pay with Stripe Checkout in the invoice currency; payment is
   recorded only from verified webhooks, exactly once (PRD §25.13).
4. Administrators record bank transfers; partial payments update the
   outstanding balance and status (PRD §25.14, §25.15).
5. Receipts are issued and emailed only for confirmed payments (PRD §25.17).
6. Every financial change is in a transaction and audited (PRD §25.16).
7. NZD and USD amounts are never added together anywhere (PRD §25.18).
8. Overdue invoices are flagged and reminders sent on schedule.

### 11. Deliverables
Complete billing workflow (PRD §24 Phase 6).

### 12. Implementation tasks
- [ ] **P6-01** Confirm ADR-015 details, OD-07 defaults, OD-14, OD-16, OD-17; billing settings migration and admin form (admin only); issuing blocked until required agency details exist.
- [ ] **P6-02** `invoices` and `invoice_items` with checks, generated outstanding column, status derivation and immutability; policies.
- [ ] **P6-03** `Billing::InvoiceBuilder` for fixed instalments, milestones and time entries with claims; unbilled work page; builder UI.
- [ ] **P6-04** `Billing::InvoiceIssuance`: lock, recalc, number, snapshot; `InvoicePdf`; `BillingMailer.invoice_issued` with PDF.
- [ ] **P6-05** Void invoices and credit notes (`Billing::InvoiceVoid`, `Billing::CreditNoteIssuance`, `CreditNotePdf`).
- [ ] **P6-06** Portal invoices list and detail, PDF download, payment proof upload; dashboard widgets.
- [ ] **P6-07** `payments`, `payment_allocations`, `Billing::PaymentRecorder`, unallocated handling; `receipts`, `Billing::ReceiptIssuance`, `ReceiptPdf`, `BillingMailer.payment_receipt`.
- [ ] **P6-08** Bank transfer recording UI and allocation of unallocated payments (same organisation and currency).
- [ ] **P6-09** Stripe gem, initializer and key-mode boot guard; `Billing::StripeCheckout`; Pay Now; confirmation page with live status.
- [ ] **P6-10** Webhook endpoint, `stripe_webhook_events`, `StripeEventJob`, `Billing::StripeEventProcessor` for the events in integrations §2.4.
- [ ] **P6-11** Refunds: webhook-driven refund records, admin refund through the Stripe API, manual refund records for bank transfers (per OD-17).
- [ ] **P6-12** Admin "needs attention" page and Stripe events list with retry.
- [ ] **P6-13** `InvoiceOverdueJob`, `PaymentReminderJob`, `BillingMailer.payment_reminder`; `invoice.overdue` and `payment.received` notifications.
- [ ] **P6-14** `StripeReconciliationJob` and its report.
- [ ] **P6-15** Admin dashboard financial widgets per currency.
- [ ] **P6-16** Concurrency tests and the client invoice payment system test; full billing policy and tampering tests.
- [ ] **P6-17** Phase gate and Phase 6 summary.

---

## Phase 7 - Reports and Operations

### 1. Objectives and scope
Financial, CRM and project reports with CSV export, the complete admin
dashboard (PRD §5.1), consolidated agency settings and the audit log viewer.

### 2. Dependencies
P6. OD-18 (internal cost rates) decides whether profitability can be shown.

### 3. Database migrations
None planned. Add indexes only if `EXPLAIN` on realistic seed volumes shows a
need.

### 4. Models and associations
No new models. Query objects under `app/models/reports/` (plain Ruby,
returning rows grouped by currency where money is involved).

### 5. Controllers and routes
```ruby
namespace :admin do
  namespace :reports do
    root "overview#show"
    resource :financial, only: %i[show], controller: "financial"
    resource :crm, only: %i[show], controller: "crm"
    resource :projects, only: %i[show], controller: "projects"
    resource :workload, only: %i[show], controller: "workload"
  end
  resources :audit_logs, only: %i[index show]
  namespace :settings do
    root "general#edit"
    resource :general, :billing, :notifications, :security, only: %i[edit update]
  end
end
```
Each report action responds to `html` and `csv`.

### 6. Services and jobs
`Reports::Revenue`, `Reports::Receivables`, `Reports::PaymentTrends`,
`Reports::Pipeline`, `Reports::Conversion`, `Reports::ProjectDelivery`,
`Reports::BillableHours`, `Reports::Workload`; `CsvExport` (formula-injection
escaping). Large exports (if any) run in a job and email a download link.

### 7. UI pages and reusable components
Reports overview, financial (revenue by currency, payments received,
outstanding and overdue, by client, by project, monthly trend), CRM (leads by
stage and source, conversion rate, won/lost, proposal acceptance rate),
projects (active, completed, delayed, milestone completion, billable hours,
budget versus invoiced; profitability only if OD-18 provides costs), staff
workload; date range filter; simple charts (server-rendered bars with
accessible tables; no chart library unless needed); settings area with tabs;
audit log viewer with filters.

### 8. Authorization requirements
`ReportPolicy` (headless): financial needs `can_view_finance`, CRM needs
`can_manage_leads`, project reports for admins and PMs (own projects).
Settings and audit log admin only. CSV exports follow the report's policy.

### 9. Automated tests
Report queries against factory-built data with known totals per currency (never
summed across currencies), date boundaries in the agency time zone,
conversion rate maths, CSV escaping, policy tests, request tests for CSV
downloads.

### 10. Acceptance criteria
1. Reports in PRD §17 display accurate figures, money grouped by currency
   (PRD §25.20).
2. CSV exports are available for each report and safe from formula injection.
3. The admin dashboard shows every PRD §5.1 metric with currency separation.
4. Agency settings are editable in one place by administrators.
5. Administrators can search the audit log.

### 11. Deliverables
Business operations dashboard (PRD §24 Phase 7).

### 12. Implementation tasks
- [ ] **P7-01** Decide OD-18; report framework: `ReportPolicy`, date range filter, currency grouping helper, `CsvExport` with escaping.
- [ ] **P7-02** Financial reports and CSV.
- [ ] **P7-03** CRM reports and CSV.
- [ ] **P7-04** Project reports, billable hours, budget versus invoiced (profitability per OD-18) and CSV.
- [ ] **P7-05** Staff workload report and CSV.
- [ ] **P7-06** Complete admin dashboard (all PRD §5.1 widgets).
- [ ] **P7-07** Consolidated settings area (general, billing, notifications, security including session lengths).
- [ ] **P7-08** Audit log viewer with filters.
- [ ] **P7-09** Tests for queries, CSV and policies.
- [ ] **P7-10** Phase gate and Phase 7 summary.

---

## Phase 8 - Production Readiness

### 1. Objectives and scope
Security review, accessibility review, performance work, end-to-end testing
in staging, deployment, monitoring, backups with a tested restore, and
production documentation (PRD §24 Phase 8).

### 2. Dependencies
P1-P7. Decisions: OD-01, OD-02, OD-03, OD-04, OD-08, OD-15, plus every go-live
item in `deployment.md` §9.

### 3. Database migrations
Optional append-only trigger on `audit_logs` (switch to `structure.sql` if
added); indexes from the performance review.

### 4. Models and associations
No new models.

### 5. Controllers and routes
`mount MissionControl::Jobs::Engine, at: "/admin/jobs"` behind the
administrator constraint (optional). Optional `/webhooks/resend` for delivery
events.

### 6. Services and jobs
Resend delivery-event processing (optional), alerting for failed jobs and
webhooks.

### 7. UI pages and reusable components
No new product UI. Runbooks in `docs/runbooks/`.

### 8. Authorization requirements
Full review of every policy against `authorization.md`; route audit confirming
every admin and portal route is authenticated and authorized; job dashboard
admin only.

### 9. Automated tests
Full suite green; system tests run against staging-like configuration;
axe checks on every page type; restore drill verification script.

### 10. Acceptance criteria
1. Security review completed with findings fixed or explicitly accepted.
2. Accessibility review against WCAG 2.2 AA completed (PRD §25.23).
3. No N+1 queries on key pages; pages paginated; images optimised.
4. Production deployed with secrets managed securely, backups running and a
   successful restore drill, monitoring and alerts live (PRD §25.24).
5. Runbooks exist for deploy, rollback, restore, secret rotation, Stripe event
   replay and incident response.
6. All PRD §25 acceptance criteria verified and recorded.

### 11. Deliverables
Production-ready Nodeva Digital platform (PRD §24 Phase 8).

### 12. Implementation tasks
- [ ] **P8-01** Security review: Brakeman clean, risk register (architecture §8) walk-through, policy and route audit, CSP and security headers, dependency review, secret scan of the repository history.
- [ ] **P8-02** Accessibility review: axe on every page type, keyboard-only pass, screen reader spot checks (VoiceOver and NVDA), fixes.
- [ ] **P8-03** Performance: `strict_loading` audit, `EXPLAIN` on main queries with realistic seed volume, public page caching, image variant review.
- [ ] **P8-04** Decide OD-01, OD-04, OD-08, OD-15; provision staging and production per `deployment.md`.
- [ ] **P8-05** Production configuration and deployment pipeline (Kamal or chosen host), secrets, `APP_HOST`, SSL, host checks.
- [ ] **P8-06** Object storage buckets, CORS, versioning and lifecycle rules.
- [ ] **P8-07** Resend domain verification with SPF, DKIM and DMARC; optional delivery webhooks.
- [ ] **P8-08** Stripe live account setup, restricted keys, live webhook endpoint, small live payment and refund test.
- [ ] **P8-09** Monitoring: error tracker, uptime checks, Mission Control Jobs, failed job and webhook alerts.
- [ ] **P8-10** Backups configured; restore drill performed; `docs/runbooks/restore.md`.
- [ ] **P8-11** End-to-end pass in staging covering every PRD §25 criterion with Stripe test mode and real staging email.
- [ ] **P8-12** Optional `audit_logs` append-only trigger.
- [ ] **P8-13** Runbooks: deploy, rollback, secret rotation, Stripe event replay, incident response.
- [ ] **P8-14** Launch checklist (`deployment.md` §9) completed; go-live.

---

## Recommended first milestone

**Milestone 1 = Phase 1 (Foundation), tasks P1-01 to P1-22.** It has no
external dependencies, unblocks every later phase, and puts the riskiest
cross-cutting pieces (authentication, MFA, Pundit default deny, UUIDs, CI with
tests, themes and layouts) in place before any business data exists.

Launch is all at once after Phase 8 (OD-11), so the platform stays local
(and on staging from P5) until the P8 launch checklist is complete.
