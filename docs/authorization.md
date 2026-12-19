# Authorization

User roles, permissions and client-organisation isolation for TechDrive.
Authentication and MFA decisions: ADR-009, ADR-010, ADR-024. Pundit: ADR-011.

## 1. Principles

1. **Default deny.** `ApplicationPolicy` returns `false` for every action and
   an empty scope. Each policy opens only what it needs.
2. **Every action is authorized.** Base controllers for `Admin::` and
   `Client::` run `after_action :verify_authorized` (and
   `verify_policy_scoped` on `index`). Skipping requires an explicit, reviewed
   `skip_authorization` with a comment.
3. **Load through scopes.** Records are found through `policy_scope(...)` or
   through an already-authorized parent (`@project.milestones.find(id)`).
   Never `Model.find(params[:id])` in `Admin::` or `Client::` controllers.
4. **Never trust identifiers or roles from requests.** Parent IDs come from the
   URL-scoped record. Roles, permissions, organisation IDs, statuses and
   amounts are never permitted in client-facing strong params.
5. **Authorize the record, not the session.** Policies check the record's own
   organisation and project against the user's memberships. A "current
   organisation" chosen in the portal UI only filters what is shown; it is
   never the security boundary.
6. **Fail closed and quietly.** In the portal, missing or forbidden records
   return 404 so record existence is not revealed. In the admin, a forbidden
   action returns 403 with a friendly page.

## 2. Actors

| Actor | How it is determined |
|---|---|
| Visitor | No session |
| Administrator | Active `staff_memberships` row with `role = admin`. There is exactly one, created by `bin/rails techdrive:create_admin`; it has full control (decided 2026-10-26) |
| Staff | Active `staff_memberships` row with any other role: `staff`, `developer`, `customer_support` or `bookkeeper`. These roles are job labels only; access comes from the flags in §2.1 |
| Client user | One or more active `organization_memberships` rows |
| System | Jobs, webhooks; acts without a user and is logged as `actor_label` `system`/`stripe`/`resend` |
| Proposal recipient | Holder of a valid proposal review link (OD-06, 22b); no session and no user record; may accept or reject the proposal once (22c); logged as `actor_label` `recipient` |

A deactivated user (`users.deactivated_at`) or membership (`deactivated_at`)
grants nothing. A user is never both staff and a client contact (ADR-024).

The app never grants or removes the administrator role: staff management
offers only the job roles above, refuses `admin` from any request, and the
administrator cannot deactivate their own account. New job roles need a
migration that widens `staff_memberships_role_check`.

### 2.1 Staff capability flags (A-04, OD-09)

| Flag | Grants | Default for staff |
|---|---|---|
| `can_manage_leads` | See and edit all leads, assign leads, create proposals | false (staff still see leads assigned to them) |
| `can_manage_content` | CMS: pages, services, portfolio, testimonials, FAQs, navigation, media | false |
| `can_view_finance` | Read invoices, payments, receipts, financial reports | false |
| `can_manage_finance` | Create and issue invoices, record bank transfers, issue credit notes, refunds | false (requires `can_view_finance`) |
| `can_access_support` | Read-only view of every client organisation, project and conversation, for customer support. Enforced from feature 31 (project conversations); feature 17 should also honour it for organisation records | false |
| `can_manage_projects` | Create projects, assign staff, change billing terms (otherwise administrator-only). Enforced from feature 24 | false |
| `can_approve_time` | Approve time entries before invoicing. Enforced from feature 27 | false |
| `can_view_reports` | Workload and project reports without money figures; financial reports stay under `can_view_finance`. Enforced from feature 42 | false |

The last four were added in feature 7 (2026-10-26) and are stored and editable
now; until their features ship they open nothing. Each of those features must
read its flag through `user.staff_can?` in its policies.

Picking a job role in the staff forms pre-ticks its usual flags
(`StaffMembership::ROLE_DEFAULT_FLAGS`: customer support gets
`can_access_support`; bookkeeper gets `can_view_finance` and
`can_manage_finance`). Roles never grant anything; only the saved flags do.

Administrators have every capability implicitly. Staff management, agency
settings, audit log and webhook/email logs are administrator-only and have no
flag.

### 2.2 Client organisation roles (A-05)

| Role or flag | Grants within its organisation |
|---|---|
| `owner` | All organisation projects, proposals, invoices, payments; invite and manage organisation users; implies `billing_contact` and `approver` |
| `collaborator` | Only projects they have a `project_memberships` row on |
| `billing_contact` flag | Proposals, invoices, payments and receipts for the organisation; pay invoices |
| `approver` flag | Approve or request changes on milestones, approve or reject change requests, accept or reject proposals, on projects they can see |

## 3. Permission matrix

`A` = administrator, `S` = staff (base), `S+flag` = staff with that flag,
`Sp` = staff who is a member of the project, `PM` = the project's manager,
`O` = client owner, `C` = client collaborator on the project, `B` = billing
contact, `Ap` = approver. Blank means no access.

### 3.1 Internal resources

| Resource / action | A | Staff |
|---|---|---|
| Dashboard | full | own workload, assigned projects and leads |
| Staff accounts and permissions | manage | |
| Agency settings (`Admin::SettingsPolicy`, `/admin/settings`) | manage | |
| Email log (`Admin::EmailDeliveryPolicy`, `/admin/email-deliveries`) | read | |
| Audit log, webhook log, jobs | read | |
| Leads: list/show (`Admin::LeadPolicy`, `/admin/enquiries` from 16a, `/admin/leads` from 18, the pipeline `/admin/leads/pipeline` and the archived list `/admin/leads?status=archived` from 19a) | all | assigned to them; all with `can_manage_leads` (19b) |
| Leads: edit, stage change, notes, follow-ups (notes: `Admin::LeadActivityPolicy`, `/admin/leads/:id/activities`, 18; stage change, Mark as lost, archive and restore: `Admin::LeadPolicy#update?`, `/admin/leads/:id/stage`, `/loss`, `/archive`, 19a; follow-ups: `Admin::FollowUpPolicy`, `/admin/leads/:id/follow-ups` and `/admin/leads/:id/follow-ups/:id/completion`, 20) | all | assigned to them; all with `can_manage_leads` (19b) |
| Follow-ups: choose who a follow-up is for (`Admin::FollowUpPolicy#choose_assignee?`, 20) | yes | `can_manage_leads`; others' follow-ups are their own |
| My follow-ups (`Admin::FollowUpPolicy`, `/admin/follow-ups`, 20) | own | own |
| Leads: assign (`Admin::LeadPolicy#assign?`, `/admin/leads/:id/assignment`, 19b) | yes | `can_manage_leads` |
| Lead conversion (`Admin::LeadPolicy#convert?`, `/admin/leads/:id/conversion/new` and `POST /admin/leads/:id/conversion`, 23) | yes | `can_manage_leads` |
| Proposals: list, view, draft and edit drafts (`Admin::ProposalPolicy`; the list `/admin/proposals`, a preview at `/admin/proposals/:id`, edit at `/admin/proposals/:id/edit`; drafting from a lead at `/admin/leads/:id/proposals/new` and from an organisation's Proposals tab at `/admin/clients/:id/proposals`, 21b); download as a PDF at `/admin/proposals/:id/pdf`, for everyone who can view the preview (21d; an issued proposal's stored PDF, 22a); issue at `/admin/proposals/:id/issue/new` (`issue?`, 22a), after which the proposal can't be edited; revise an issued proposal that wasn't accepted into one new draft with `POST /admin/proposals/:id/revision` (`revise?`, 22d) | yes | `can_manage_leads` |
| Client organisations: list/show (`Admin::ClientOrganizationPolicy`, `/admin/clients`, with its Profile and Contacts tabs) | all | all with `can_manage_leads`; organisations of their projects once projects exist (24) |
| Client organisations: create/edit, archive/restore | yes | `can_manage_leads` |
| Client contacts (`Admin::OrganizationMembershipPolicy`, `/admin/clients/:id/contacts`): invite (`Clients::Invite`), change role and flags, resend a pending invitation, deactivate and reactivate (17b) | yes | `can_manage_leads` |
| Projects: list/show | all | `Sp` |
| Projects: create, assign staff, change billing terms | yes | |
| Projects: edit details, status, progress | yes | `PM` |
| Phases, milestones: create/edit, submit for approval | yes | `Sp` |
| Milestone billing fields (billable, amount) | yes | `can_manage_finance` |
| Tasks and task comments | yes | `Sp` |
| Time entries: own | yes | own entries on projects they are members of |
| Time entries: approve | yes | `PM` |
| Project files: upload, change visibility | yes | `Sp` |
| Conversations: client and internal | all projects | `Sp` |
| Change requests: review, quote | yes | `Sp` (quote amounts: `PM` or `can_manage_finance`) |
| Invoices, payments, receipts: read | yes | `can_view_finance` |
| Invoices: create, issue, void; credit notes; record bank transfers; refunds | yes | `can_manage_finance` |
| Notifications: own list, mark read (`Admin::NotificationPolicy`, `/admin/notifications`, the top bar bell, 19b) | own | own |
| CMS content: pages, sections, FAQs, navigation links, media library. The admin screens and `Admin::ContentPolicy` were removed on 2026-12-05 (the public site became a fixed design); the flag stays, unused, for a future content screen | yes | `can_manage_content` |
| Reports: financial | yes | `can_view_finance` |
| Reports: CRM | yes | `can_manage_leads` |
| Reports: projects and workload | yes | `PM` for their projects |
| CSV exports | yes | same as the matching report |

### 3.2 Client portal resources

| Resource / action | O | C | B flag | Ap flag |
|---|---|---|---|---|
| Portal dashboard | org-wide | own projects | adds invoices | adds pending approvals |
| Projects: show, progress, milestones | all org projects | member projects | | |
| Tasks | not visible to clients in v1 | | | |
| Client conversations: read, post, attach | yes | member projects | | |
| Internal conversations | never | never | never | never |
| Project files with `visibility = client`: view, download | yes | member projects | | |
| Upload files | yes | member projects | | |
| Change requests: submit, view | yes | member projects | | |
| Change requests: approve/reject quote | yes | | | yes (visible projects) |
| Milestones: approve / request changes | yes | | | yes (visible projects) |
| Proposals: view | yes | | yes | |
| Proposals: accept/reject | yes | | yes | yes |
| Invoices, payments, receipts: view, download | yes | | yes | |
| Pay invoice (Stripe) | yes | | yes | |
| Upload payment proof | yes | | yes | |
| Organisation users: invite, change flags | yes | | | |
| Own profile, password, sessions, notification preferences | yes | yes | yes | yes |

Proposals issued to a lead before conversion are reached through the signed
proposal link (OD-06), authorized by the token, not by membership.

## 4. Pundit implementation

### 4.1 Policy context

`pundit_user` returns `Current.user`. Helper methods live on `User` and are
memoized per request:

```ruby
user.admin?                     # active staff membership with role admin
user.staff?                     # any active staff membership
user.client?                    # any active organisation membership
user.staff_can?(:manage_leads)  # admin or flag
user.member_of_project?(project)
user.organization_membership_for(organization)  # active membership or nil
```

### 4.2 Policy layout

```text
app/policies/
  application_policy.rb           # default deny, shared helpers
  admin/                          # policies for internal screens where rules differ by namespace
  client/                         # portal policies (Client::ProjectPolicy, ...)
  lead_policy.rb, lead_activity_policy.rb, proposal_policy.rb, project_policy.rb, milestone_policy.rb,
  task_policy.rb, time_entry_policy.rb, project_file_policy.rb,
  conversation_policy.rb, message_policy.rb, change_request_policy.rb,
  invoice_policy.rb, payment_policy.rb, receipt_policy.rb, credit_note_policy.rb,
  client_organization_policy.rb, organization_membership_policy.rb, staff_membership_policy.rb,
  content_policy.rb (headless, CMS), report_policy.rb (headless),
  settings_policy.rb (headless), audit_log_policy.rb
```

Feature 17b added `Admin::OrganizationMembershipPolicy` for client contacts.
It has no scope: contacts are always loaded through an organisation from
`Admin::ClientOrganizationPolicy::Scope`, so another organisation's contact is
a 404.

Feature 18 added `Admin::LeadActivityPolicy` for notes on a lead's timeline,
next to `Admin::LeadPolicy` (16a). It has no scope either: activities are
always loaded through a lead from `Admin::LeadPolicy::Scope`. Notes are only
created; nothing edits or deletes them, and the actor is always the signed-in
user. Until assignment arrives in feature 19b, both policies admit
administrators and staff with `can_manage_leads` only.

Feature 19a added `update?` to `Admin::LeadPolicy` for the stage change, Mark
as lost, archive and restore actions. Each controller authorizes the action
before anything else, then finds the lead through
`Admin::LeadPolicy::Scope`, so a lead outside the scope is a 404. The stage
change and the lost reason are recorded as `stage_change` activities by the
signed-in user; archive and restore as `system` activities. Nothing deletes a
lead. `update?` admits the same users as `index?` until 19b narrows staff
without `can_manage_leads` to their assigned leads.

Feature 19b made the lead rows above take effect. `Admin::LeadPolicy::Scope`
is every lead for administrators and staff with `can_manage_leads`, only the
leads assigned to them for other active staff, and none for anyone else.
`index?`, `update?` and `Admin::LeadActivityPolicy#create?` admit every active
staff member, so the scope alone decides which leads they see and work on; a
lead outside it is a 404. The new `assign?` admits only `can_manage_leads`, and
`/admin/leads/:id/assignment` checks it before finding the lead. Only
`User.assignable` people (active users with an active staff membership) can be
chosen. Each change is recorded as an `assignment` activity by the signed-in
user; the timeline is the record, so assignment writes no audit log event.
`Admin::NotificationPolicy` admits every active staff member, and its scope is
only the notifications addressed to them, so another user's is a 404. The
bell's Turbo stream is signed for `[user, :notifications]` and rendered only in
the admin shell for the signed-in user. A notification whose lead the user can
no longer open stays in their list, and its link answers 404. Recipients are
worked out when the job runs (rule 6 in §5).

Feature 20 added follow-ups. `Admin::FollowUpPolicy#create?` and `#complete?`
admit every active staff member, and both controllers authorize before finding
the lead through `Admin::LeadPolicy::Scope` and the follow-up through the lead,
so a lead outside the scope, or another lead's follow-up, is a 404. A
follow-up can be for anyone who can open its lead (`Lead#follow_up_assignees`:
active lead managers and the lead's assignee). Only `choose_assignee?`
(`can_manage_leads`) picks from that list; everyone else's follow-ups go to
themselves, whatever the form sends. Anyone who can open the lead can mark a
follow-up done, and the follow-up records who did. An archived lead takes no
new follow-ups and no completions until it is restored. The `/admin/follow-ups`
scope is the user's own follow-ups on leads they can still open, so losing a
lead hides its follow-ups. `FollowUpReminderJob` applies the same check when it
runs (rule 6 in §5): an assignee who can no longer open the lead gets no email.

Feature 23 added lead conversion. `Admin::LeadPolicy#convert?` admits only
`can_manage_leads`, and `/admin/leads/:id/conversion` checks it before finding
the lead through `Admin::LeadPolicy::Scope`, so other staff get 403 even for a
lead assigned to them. Only a current Won lead that hasn't been converted can
be; anything else goes back to the lead's page. The organisation linked must be
an existing, unarchived one, looked up and locked on the server; the contact is
added through the same `Clients::Invite` checks as the Contacts tab (no staff
email, no deactivated person), and their email is sent only after the
conversion commits. A converted lead stays Won: stage moves, from its page or
the pipeline, and Mark as lost are refused. The conversion is recorded as a
`conversion` activity and a `lead.converted` audit event by the signed-in user.

Feature 10 placed the CMS and settings policies under `admin/`
(`Admin::ContentPolicy`, `Admin::SettingsPolicy`) with the other internal
screens; the content policy went with the content screens on 2026-12-05.
Active Storage's direct-upload endpoint answers 404 for everyone
(`config/initializers/active_storage.rb`), so with the media library gone
nothing in the app accepts uploads.

Portal controllers call namespaced policies explicitly
(`authorize [:client, @project]`, `policy_scope([:client, Project])`) because
client rules differ from staff rules for the same model. This keeps each
policy small and readable instead of branching on user type everywhere.

### 4.3 Scope examples

```ruby
# Admin scope for projects
class ProjectPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if user.admin?
      return scope.none unless user.staff?
      scope.joins(:project_memberships).where(project_memberships: { user_id: user.id })
    end
  end
end

# Portal scope for projects
class Client::ProjectPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      owned = scope.where(client_organization_id: user.active_organization_memberships.owner.select(:client_organization_id))
      member = scope.joins(:project_memberships).where(project_memberships: { user_id: user.id })
      scope.where(id: owned).or(scope.where(id: member))
    end
  end
end
```

Child records are scoped through their project or organisation scope, for
example `Client::InvoicePolicy::Scope` returns invoices of organisations
where the user is owner or billing contact.

### 4.4 Error handling

```ruby
rescue_from Pundit::NotAuthorizedError, with: :forbidden  # admin: 403 page
# Client::BaseController overrides it to render 404
```

Unauthenticated requests to `/admin` or `/portal` redirect to sign-in and
store the requested path (validated as internal before redirecting back).

## 5. Tenant isolation rules

1. Portal queries start from a policy scope derived from the user's
   memberships.
2. Nested routes load children through the parent association; a child ID
   from another parent raises 404.
3. Forms never accept `client_organization_id`, `project_id`, `user_id`,
   `role`, `status`, amounts or currency from client users. These are set
   from the scoped parent or by services.
4. File downloads go through authorized controllers (ADR-017). Private blobs
   never get permanent URLs in HTML.
5. Turbo Stream names are rendered only inside authorized views, are signed,
   and internal content uses separate streams (ADR-022).
6. Notification and email recipients are computed at send time from current
   memberships, so removing a user's membership stops their notifications.
7. Activity timelines shown to clients read only `audit_logs.visibility =
   'client'` rows for their organisation.
8. Search, autocomplete and JSON endpoints use the same scopes and return only
   permitted attributes.

## 6. Authentication and session rules

| Rule | Detail |
|---|---|
| Sign-in | Email and password, `rate_limit to: 10, within: 3.minutes` on `SessionsController#create` (generator default) |
| No public sign-up | Staff created by administrators; clients by invitation (ADR-009) |
| Invitation | Signed, purpose-scoped token valid 7 days, single use (invalidated by `invitation_accepted_at`), replaced on resend or when a pending client user is invited to another organisation, and killed when a pending invitee is reactivated (resend to send a new one). Refused while the invitee has no active staff or organisation membership. A client user who has already accepted gets an access notice linking to `/portal` instead of a link. Tokens are filtered from the "Started" request log line |
| Proposal review | Signed, purpose-scoped `:review` token (22b) emailed in the issued proposal email and stored nowhere. Valid 30 days or until the proposal's expiry date (inclusive, Pacific/Auckland), whichever is sooner, and only while the proposal is `sent` or `viewed`: the token embeds that, so a decision, the expiry job (22d) or the issue of its revision (22d) invalidates every link. Every failure gets the same 404 page. `/proposal_reviews/:token` needs no sign-in, is marked noindex, and its token is filtered from the "Started" request log line. The first use moves `sent` to `viewed` under the row lock and writes `proposal.viewed` once. The page ends with accept and reject forms (22c) that post to `/proposal_reviews/:token/decision` under the same token and the same 404 page. `Crm::ProposalAcceptance` re-checks status and expiry under the row lock, refuses a form whose digest isn't the issued terms', records the one decision with the request's IP address and browser, and writes `proposal.accepted` or `proposal.rejected`. The status change closes the link, so the confirmation after it is shown once from the flash, which holds no token. The signer's name, email and reason are filtered from logged parameters |
| Password reset | Generator flow with generic responses; resets destroy all other sessions |
| MFA | Emailed 6-digit code required for administrators on every new session before any authenticated page loads (ADR-010): HMAC digest bound to the session, 10-minute expiry, 5 attempts, a new code replaces the old one, resend at most 1 per minute and 5 per hour. Routes: `GET`/`PATCH /mfa/challenge`, `POST /mfa/code` |
| Session expiry | 14 days of inactivity for staff and clients, 12 hours for administrators; absolute maximum 30 days (confirmed 2026-10-25) |
| Session revocation | Users can see and end their sessions; administrators can end any user's sessions; deactivation ends all sessions |
| Cookies | Signed permanent cookie from the generator, `httponly`, `same_site: :lax`, `secure` in production |
| CSRF | Rails default for all non-webhook controllers |
| First administrator | `bin/rails techdrive:create_admin` prompts for name, email and password; refuses if an administrator exists |

## 7. Audit events

Written through `AuditLog.record!(action:, actor:, auditable:, ...)`.

| Category | Events |
|---|---|
| Security | `session.created`, `session.failed`, `session.revoked` (reasons `signed_out`, `expired`, `deactivated`, `ended_by_user`), `password.reset`, `password.changed` (from `/account`, ends other sessions), `mfa.code_sent`, `mfa.verified`, `mfa.failed`, `user.invited` (also on resend, with `resent: true`; for a client contact also `client_organization`, `organization_membership_id` and `role`, written only when the email carries an invitation link), `user.invitation_accepted`, `user.deactivated`, `user.reactivated` |
| Permissions | `staff.created`, `staff.permissions_changed`, `organization_membership.changed` (on the membership, with `client_organization`; metadata `change`: `added` with `role`, `billing_contact` and `approver`, `updated` with `changes` of only what changed, `deactivated` or `reactivated`), `project_membership.changed` |
| Commercial | `proposal.issued`, `proposal.viewed`, `proposal.accepted`, `proposal.rejected`, `proposal.revised` (staff, on the original), `proposal.expired` (`system` after the expiry date, or the staff member who issued its revision), `lead.converted`, `change_request.quoted`, `change_request.approved`, `milestone.approved`, `milestone.changes_requested` |
| Financial | `invoice.issued`, `invoice.voided`, `payment.recorded`, `payment.allocated`, `payment.refunded`, `credit_note.issued`, `receipt.issued`, `stripe.event_failed`, `payment.unallocated` |
| Content | `content.published`, `content.unpublished` (pages, sections, FAQs and navigation links; metadata `{ type: }`; a repeated publish or unpublish records nothing) |
| Settings | `settings.changed` (with changed keys, never secret values) |

## 8. Authorization tests (required per phase)

- **Policy unit tests** for every policy: each actor type against each
  action, including the deny cases.
- **Request tests** for every `Client::` route: owner of another organisation
  gets 404; collaborator on another project gets 404; billing-only actions
  refused for a collaborator without the flag.
- **Request tests** for `Admin::` routes: staff without the flag or project
  membership get 403; deactivated users are signed out.
- **Parameter tampering tests:** submitting `client_organization_id`,
  `role`, `status`, `amount_cents` or `currency` in client forms has no
  effect.
- **Stream tests:** internal conversation broadcasts never target client
  streams.
- A shared spec helper (`spec/support/world.rb`) builds a standard world: two organisations,
  each with an owner, a collaborator and a billing contact; two projects per
  organisation; an administrator; a staff member on one project; a staff
  member on none.
