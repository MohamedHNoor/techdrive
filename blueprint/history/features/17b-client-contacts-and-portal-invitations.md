# Feature: Client contacts and portal invitations

**From build-plan:** feature 17b
**Build attempt:** 1
**Status:** verified
**Branch:** feature/client-contacts-and-portal-invitations

## Goal

Administrators, and staff with `can_manage_leads`, can add people to a client
organisation from its Contacts tab. A new person gets an emailed invitation and
lands in `/portal` once they set a password. A person who already has a client
account gets access to the organisation and an email telling them so. The same
users can change a contact's role and flags, resend a pending invitation, and
deactivate or reactivate a contact. Every change is audited. [P3-02 part, P3-03]

## In scope

- **Invite a contact** at `/admin/clients/:client_organization_id/contacts/new`:
  name, email address, role (`owner` or `collaborator`, default
  `collaborator`), and the `billing_contact` and `approver` flags.
  `Clients::Invite` handles four cases by email address:
  - **No account yet:** create the user with an unusable random password and
    `invitation_sent_at`, create the membership, and email an invitation link.
  - **Existing client user whose invitation is still pending:** create the
    membership, set `invitation_sent_at` to now (which kills the earlier link),
    and email a new invitation link.
  - **Existing client user who has accepted:** create the membership and email
    "you have access", linking to `/portal`. The submitted name is ignored, so
    the account keeps its own name.
  - **Refused, with an error on the email field and nothing saved:**
    - a staff account (ADR-024)
    - a deactivated account
    - an address that is already a contact of this organisation, active or
      deactivated. The deactivated case says to reactivate them instead.
- **`InvitationMailer.client_invitation(membership, invited_by:)`**, with HTML
  and text parts and two bodies:
  - an invitation link for a pending invitee
  - an access notice for an accepted user
- **Change role and flags** at `.../contacts/:id/edit`. Name and email are shown
  read-only. Only role, `billing_contact` and `approver` can be changed.
- **Resend invitation** for an active contact whose account is active and
  pending. It sets a new `invitation_sent_at`, which kills the old link, and
  sends a fresh email.
- **Deactivate a contact.** This sets `organization_memberships.deactivated_at`.
  Their access to this organisation ends at the next request, and their user
  account and other memberships are untouched. **Reactivate** clears the date.
- **Acceptance into `/portal`.** The existing `/invitations/:token` flow sets
  the password, and sign-in then lands client users in `/portal` (this already
  works through `area_url`). One new rule: the link is treated as invalid when
  the invitee has neither an active staff membership nor an active organisation
  membership.
- **Owners always have both flags.** An owner's membership is saved with
  `billing_contact` and `approver` true (A-05). Demoting an owner applies the
  flags submitted in the same form.
- **Contacts tab.** An "Invite contact" button and edit links appear for users
  who can manage contacts. The empty state includes the invite action.
- **Audit events** for every invite, change, resend, deactivation and
  reactivation (see Data / contracts).
- **Docs:** the audit catalogue and policy list in `docs/authorization.md`.

## Out of scope

- Owner-managed organisation members in the portal (feature 34).
- Editing a contact's name or email address, client account deactivation, and
  ending a client's sessions. Membership deactivation does not sign anyone out.
- Project memberships and collaborator project access (feature 24).
- Tracking client invitations in the email delivery log. `docs/integrations.md`
  §3.2 keeps invitation emails untracked, as for staff.
- Any rule that an organisation must keep at least one owner. No such rule is
  established, and administrators can always fix contacts.
- Pagy, pagination and timeline components (feature 18).

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`.
Implement every step in order, run that step's checks, then present one review
packet for the whole feature. Don't pause for approval between steps or create
checkpoint commits. `/complete` makes the single feature commit.

Gates (`qualityGates.regular`):
- Audit and check are manual.
- Independent review is `when-sensitive`. This feature changes account creation,
  invitation tokens and portal access (an auth and ownership boundary), so
  expect `/audit independent current` to be required before `/complete`.
- The try guide is `when-testable`.

## Build steps

- [x] **1. Membership rules and policy.** In `OrganizationMembership`, add a
  `before_validation` that sets `billing_contact` and `approver` to true when
  the role is `owner`. Keep the existing `?` overrides, because 17a rows may
  still store `false`. Add `Admin::OrganizationMembershipPolicy`, mirroring
  `Admin::StaffMembershipPolicy`:
  - `create?` and `update?` are `user.staff_can?(:manage_leads)`.
  - `resend_invitation?` is `update?`, plus an active membership, plus an
    active user whose invitation is pending.
  - `deactivate?` is `update?` and the membership is active.
  - `reactivate?` is `update?` and the membership is deactivated.

  There is no scope class: memberships are loaded only through an authorized
  organisation.
  **Done when:** model specs show that an owner saves with both flags true, that
  a collaborator keeps its submitted flags, and that demotion applies the new
  flags. Policy specs cover the administrator, staff with and without
  `can_manage_leads`, a client user and a deactivated staff user against each
  predicate and state. `bundle exec rspec spec/models/organization_membership_spec.rb spec/policies`
  passes.

- [x] **2. `Clients::Invite` and the client invitation email.**
  `app/services/clients/invite.rb` is an ActiveModel form like `Staff::Invite`:
  - Attributes: `name`, `email_address`, `role` (default `collaborator`),
    `billing_contact`, `approver`. `model_name` is `Contact`, so the param key
    is `contact`.
  - `save(organization:, invited_by:)` validates and refuses as described in
    scope. It maps the membership's `user` "is a staff member" error onto
    `email_address`.
  - In one transaction it creates or updates the user, saves the membership
    with `invited_by`, and writes the audit rows.
  - It enqueues `InvitationMailer.client_invitation(...).deliver_later` only
    after commit.
  - It rescues `ActiveRecord::RecordNotUnique` as `email_address` `:taken`.
  - It exposes `membership` and `invitation_link_sent?`.

  Add `client_invitation` to `InvitationMailer` with
  `app/views/invitation_mailer/client_invitation.{html,text}.erb` and a preview
  in `spec/mailers/previews/invitation_mailer_preview.rb`. The token comes from
  `user.generate_token_for(:invitation)` at send time, and only while the user
  is pending.
  **Done when:** the service spec covers:
  - the four email cases above, with the right users, memberships, audit rows
    and enqueued mail
  - all three refusals saving nothing and sending nothing
  - a stale earlier token failing after a pending user is re-invited
  - an owner saving with both flags
  - a simulated `RecordNotUnique` race

  The mailer spec covers both bodies, the link, the 7-day expiry wording on the
  invite body only, the fixed subjects, and an HTML-escaped organisation name.
  `bundle exec rspec spec/services/clients spec/mailers/invitation_mailer_spec.rb`
  passes.

- [x] **3. Invite screen.**
  - Routes: `resources :contacts, only: %i[ index new create edit update ]`
    inside the existing `client_organizations` `scope module:` block.
  - `Admin::ClientOrganizations::ContactsController`: `new` and `create`.
  - Gate: `before_action { authorize [ :admin, ClientOrganization ], :update? }`
    for every action except `index`, which keeps `:show?`. Refused staff get
    403 before any lookup.
  - Load the organisation through `policy_scope([ :admin, ClientOrganization ])`,
    then authorize `[ :admin, OrganizationMembership ], :create?`.
  - Strong params: `params.expect(contact: %i[ name email_address role billing_contact approver ])`.
  - Success redirects to the Contacts tab with "Invitation sent to <email>."
    when a link was sent, otherwise "Added <name>. They've been emailed that
    they can now see <organisation>."
  - Failure re-renders with 422, the form's error summary and inline field
    errors.

  `contacts/new.html.erb` uses the existing form builder:
  - a role select with a hint explaining owner versus collaborator
  - two checkboxes with hints, and a note that owners always have both

  The Contacts index gets an "Invite contact" button and an empty state with
  the same action, shown only when `policy([ :admin, OrganizationMembership ]).create?`.
  Update the controller comment that says the tab is read-only until 17b.
  **Done when:** request specs show:
  - staff without the flag get 403 on `new` and `create`
  - an unknown organisation id gives 404 for permitted users
  - a valid invite creates the user and membership and enqueues the mail
  - invalid input gives 422 with the field error
  - `user_id`, `client_organization_id`, `invited_by_id` and `deactivated_at`
    in params have no effect

- [x] **4. Change role and flags.**
  - `edit` and `update` load the membership through
    `@organization.organization_memberships.includes(:user).find(params[:id])`.
    An id from another organisation gives 404.
  - Authorize `[ :admin, @membership ], :update?`.
  - Permit only `role`, `billing_contact` and `approver` under `contact`.
  - Save, and write `organization_membership.changed` with the changed
    attributes in the same transaction, only when something changed.
  - Redirect to the Contacts tab with "Saved <name>."

  `contacts/edit.html.erb` shows name, email and status read-only, plus the
  role and flags form. In the Contacts table, the Name cell links to the edit
  page when the user can update.
  **Done when:** request specs cover:
  - 403 for staff without the flag
  - 404 for another organisation's membership
  - a role change with its audit metadata
  - a no-op save writing no audit row
  - promoting to owner storing both flags
  - tampered `user_id` and `client_organization_id` ignored

- [x] **5. Resend, deactivate and reactivate.**
  - Routes: under `contacts`, add `scope module: :contacts` with
    `resource :invitation, only: :create` and
    `resource :deactivation, only: %i[ create destroy ]`.
  - Controllers: `Admin::ClientOrganizations::Contacts::InvitationsController`
    and `...::DeactivationsController`, with the same 403-first gate. The
    membership is loaded through the organisation, and each action is
    authorized with its policy predicate. A refused state gives 403, as for
    staff.
  - Resend updates `invitation_sent_at`, writes `user.invited` with
    `resent: true`, and sends the invitation email after commit.
  - Deactivate and reactivate update `deactivated_at` and write the matching
    `organization_membership.changed` in one transaction.
  - Each action redirects to the contact's edit page with a notice and
    `status: :see_other`.
  - The edit page shows the buttons that the policy allows. Deactivate uses
    `turbo_confirm` and names the person and the organisation they lose
    access to.

  **Done when:** request specs show:
  - a resend moves `invitation_sent_at`, the old token fails and the new one
    works
  - a resend for an accepted or deactivated contact gives 403
  - a deactivated contact's user is refused by `Client::` routes when this was
    their only membership
  - a contact in two organisations keeps access to the other
  - reactivate restores access
  - every action is audited

- [x] **6. Acceptance into the portal, docs and journey.**
  - `InvitationsController#set_user_by_token` also treats the link as invalid
    when `!(@user.staff? || @user.client?)`.
  - Add the client invitation contract to `docs/authorization.md`:
    - in §3.1, the contact routes on the "invite users (17b)" row
    - in §4.2, the new policy
    - in §7, the client `user.invited` metadata and the
      `organization_membership.changed` `change` values

  **Done when:** request specs show:
  - a client invitee accepts, signs in and lands on `/portal`
  - a pending invitee whose only membership was deactivated gets the invalid
    link message
  - existing staff invitation specs still pass

  A system spec (`spec/system/client_contacts_spec.rb`) runs the whole journey:
  1. An administrator invites a new contact.
  2. The delivered email's link is opened, and a password is chosen.
  3. The contact signs in and sees the portal dashboard naming the
     organisation.

  It runs the axe helper on the invite and edit pages. The full gate below is
  green.

## Files / areas

- `app/models/organization_membership.rb`: owner flag rule.
- `app/policies/admin/organization_membership_policy.rb` (new).
- `app/services/clients/invite.rb` (new).
- `app/mailers/invitation_mailer.rb`, and
  `app/views/invitation_mailer/client_invitation.html.erb` and `.text.erb` (new).
- `config/routes.rb`: contacts `new create edit update`, plus the nested
  `invitation` and `deactivation`.
- `app/controllers/admin/client_organizations/contacts_controller.rb`.
- `app/controllers/admin/client_organizations/contacts/invitations_controller.rb` (new).
- `app/controllers/admin/client_organizations/contacts/deactivations_controller.rb` (new).
- `app/views/admin/client_organizations/contacts/index.html.erb`, plus
  `new.html.erb`, `edit.html.erb` and `_access_fields.html.erb` (new).
- `app/helpers/client_organizations_helper.rb`: only if role and flag hint
  text needs a shared home.
- `app/controllers/invitations_controller.rb`: the membership guard.
- `docs/authorization.md` §3.1, §4.2 and §7.
- Specs:
  - `spec/models/organization_membership_spec.rb`
  - `spec/policies/admin/organization_membership_policy_spec.rb`
  - `spec/services/clients/invite_spec.rb`
  - `spec/mailers/invitation_mailer_spec.rb`
  - `spec/mailers/previews/invitation_mailer_preview.rb`
  - `spec/requests/admin/client_organization_contacts_spec.rb`
  - `spec/requests/admin/client_organization_contact_actions_spec.rb` (new)
  - `spec/requests/invitations_spec.rb`
  - `spec/system/client_contacts_spec.rb` (new)

## Data / contracts

- **No migration.** `organization_memberships` already has `role` with a check
  constraint, `billing_contact`, `approver`, `invited_by_id` (FK to users),
  `deactivated_at`, and a unique `(user_id, client_organization_id)`.
  `users` already has `invitation_sent_at`, `invitation_accepted_at` and a
  unique `lower(email_address)`.
- **Invitation token:** the existing `generates_token_for :invitation`.
  - It is valid for 7 days and embeds `invitation_sent_at` and
    `invitation_accepted_at`.
  - It dies on acceptance, on resend, and on a re-invite of a pending user.
  - One link per user. Re-inviting a pending user from a second organisation
    replaces the first link, and accepting it grants every active membership.
  - Tokens are already filtered from the request log (`:token`).
- **Routes**, all on `Admin::BaseController` (admin 403 page, MFA gate):
  - `GET .../contacts/new`, `POST .../contacts`
  - `GET .../contacts/:id/edit`, `PATCH .../contacts/:id`
  - `POST .../contacts/:contact_id/invitation`
  - `POST` and `DELETE .../contacts/:contact_id/deactivation`

  `:id` and `:contact_id` are `organization_memberships.id`, always looked up
  through the URL's organisation.
- **Trusted sources:**
  - The organisation comes from the URL through the policy scope.
  - The user is found by normalized email or created.
  - `invited_by` is `Current.user`.
  - `role` and the flags come from the admin form, which is staff-only (§5.3
    forbids them only in client-facing params).
  - `user_id`, `client_organization_id`, `invited_by_id` and `deactivated_at`
    are never permitted.
- **Audit**, all with `visibility: "internal"`, `actor: Current.user` and
  `client_organization:` set:
  - `user.invited` (auditable: the user) when an invitation link is sent:
    metadata `{ organization_membership_id:, role: }`, plus `resent: true` on
    resend.
  - `organization_membership.changed` (auditable: the membership), with
    metadata `{ change: "added", role:, billing_contact:, approver: }` on add,
    `{ change: "updated", changes: { attr => [old, new] } }` on edit (only when
    something changed), and `{ change: "deactivated" }` or
    `{ change: "reactivated" }`.
  - Acceptance keeps the existing `user.invitation_accepted`.
- **Email:** sent untracked with `deliver_later` after commit. Subjects are
  fixed text with no user input:
  - invite body: "You're invited to the TechDrive client portal"
  - access body: "You have new access in the TechDrive client portal"

  The bodies name the inviter, the invitee and the organisation. HTML output is
  ERB-escaped, and text parts are not escaped (`text/plain`). The invite body
  links `invitation_url(token)`. The access body links `client_root_url`.

## Testing

Tests are a gate: `bundle exec rspec`, with `bin/rails db:test:prepare` and
`bin/rails tailwindcss:build` first. Each step lists its focused specs. The
final gate is the full `bundle exec rspec`, including system specs (Chrome
required) and `bin/rubocop`. Follow `docs/authorization.md` §8:
- policy specs for each actor and action
- `Admin::` request specs: 403 for staff without the flag, 404 for another
  organisation's membership
- parameter-tampering specs on create and update

Use `spec/support/world.rb` where it already gives two organisations with an
owner, a collaborator and a billing contact. AGENTS.md declares no separate
Verify command, and none was run while writing this spec.

## Notes for the AI

- Decisions made in this spec (flag any you'd change at review):
  - Reactivate is included, so deactivation is reversible. The unique
    `(user, organisation)` pair would otherwise block re-inviting the person.
  - Owners are stored with both flags true.
  - Contacts of an archived organisation can still be managed, matching
    organisation edit, which is not blocked when archived.
  - Membership deactivation does not end sessions, because portal policies
    check active memberships on every request.
  - The acceptance link is refused when the invitee has no active membership.
- Reuse the existing patterns:
  - `Staff::Invite`, for the form object, error import and race rescue
  - `Admin::StaffMembers::InvitationsController` and `DeactivationsController`,
    for the 403-first gate, `button_to`, `see_other` and notices
  - the `components/table` column API, `status_badge`, `contact_flags` and
    `contact_status`
- `OrganizationMembership#user_is_not_staff` already locks the user row and
  must keep running on create and reactivate.
- `User.find_by(email_address:)` applies the model's normalization.
- Keep `Clients` (services) distinct from `Client::` (the portal namespace).
- Never call `Model.find(params[:id])` directly in these controllers.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":19227,"specSha256":"46a83e47ff411bcbdafd5280105307baa0aa78694bbded0946bb1c33740c7e14","branch":"refs/heads/feature/client-contacts-and-portal-invitations","head":"241fb1063bcfdaa0b1176be17476cc15fb1d7207","baseRef":"refs/heads/main","baseCommit":"6c66fc3d2d3611fdfba2094c5893b1f20d98a368","sourceTree":"990597a14370c304ca09e0cd85e410c71e35231e","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** 241fb1063bcfdaa0b1176be17476cc15fb1d7207
**Base commit:** 6c66fc3d2d3611fdfba2094c5893b1f20d98a368
**Base ref:** main
**Spec hash:** 46a83e47ff411bcbdafd5280105307baa0aa78694bbded0946bb1c33740c7e14
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-08T21:37:07Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-08T21:46:05Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 -uall`: pass (target, base and spec hash match; only `blueprint/context/review.md` differed before review)
- `bin/rubocop`: pass (269 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 security warnings)
- `bundle exec rspec` (first full run): fail (1023 examples, 35 failures, all system specs, all `Selenium::WebDriver::Error::InvalidSessionIdError` from a Chrome renderer disconnect in this environment)
- `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"`: pass (969 examples, 0 failures)
- `bundle exec rspec spec/system/client_contacts_spec.rb`: pass (1 example, 0 failures)
- `bundle exec rspec spec/system`: pass (54 examples, 0 failures; with the run above, all 1023 examples pass)
- `bin/bundler-audit`, `bin/importmap audit`: unavailable (network-backed advisory checks, not run without approval)

## Evidence

- Reviewed every file in `6c66fc3..241fb10` (26 files: controllers, model, policy, service, mailer and views, routes, `docs/authorization.md`, the spec, and all new and changed specs), plus the callers and contracts they rely on: `User`, `StaffMembership`, `Staff::Invite`, `Admin::StaffMembers::InvitationsController`, `Admin::BaseController`, `ApplicationPolicy`, `Admin::ClientOrganizationPolicy`, `Client::BaseController`, `Authentication#area_url`, `AuditLog.record!`, `confirm_controller.js`, the toast partial and `ClientOrganizationsHelper`.
- Security: every new admin action authorizes `ClientOrganization#update?` before any lookup, loads the organisation through the policy scope and the membership through that organisation, then applies the matching `Admin::OrganizationMembershipPolicy` predicate. Strong params exclude ids and state, and the tampering specs prove it. The acceptance guard runs on both `show` and `update`. Tokens are generated at send time and only for pending accounts. Mail subjects are fixed text and HTML bodies are escaped. The Deactivate confirm message is set with `textContent`. Brakeman reports nothing.
- Data integrity: invite, edit, resend, deactivate and reactivate each write their audit rows in the same transaction as the change. Email is enqueued after commit, and a spec proves this for invite. `RecordNotUnique` maps to `email_address :taken`. The ADR-024 row lock still runs on create and reactivate.
- Performance: the Contacts tab's new name links use the preloaded user, so no per-row query was added. The edit and action controllers load the membership with `includes(:user)`.
- Tests: the Done-when items in steps 1 to 6 are covered, apart from the missing assertions in the pending-account re-invite example (F-38). The delta has no skipped, focused or placeholder tests.
- F-37 was re-examined because two of its files changed. It is still open, with a resolution note added. No other existing finding touches this delta.

## Findings

- F-38 [P3] open: the pending-account re-invite example never checks the new membership, its audit row or the email (`spec/services/clients/invite_spec.rb:108`)
- F-37 [P3] open: re-examined and still open (no query-count spec for the Contacts tab)

## Remaining risk

- `bin/bundler-audit` and `bin/importmap audit` were not run (network-backed), and neither was `bin/ci` as a whole. The new code adds no dependencies.
- The first full `bundle exec rspec` run lost all 35 of its system specs to a Chrome renderer crash. The system suite then passed in full (54 examples), so the browser environment here is flaky, independent of this delta.
- `bin/rails db:test:prepare` and `bin/rails tailwindcss:build` were not re-run. The existing test database and CSS build were used. The build dates from 2026-12-07, before the target commit, but it already contains the classes the new views use.
- Unverified race: two near-simultaneous invites of the same pending account to the same organisation. The second request waits on the first's user-row update. `@membership.save!` then re-runs the uniqueness validation and raises `ActiveRecord::RecordInvalid`, which `Clients::Invite#save` does not rescue, so the user sees a 500 instead of the `:taken` error. The transaction rolls back, so nothing is written. This was reasoned from the code, not reproduced.
- Design note, not a defect against the spec: reactivating a pending contact's membership makes their original link usable again if it is still within 7 days. Reactivating a user account kills it instead (`User#reactivate!`). `docs/authorization.md` §6 says "killed when a pending invitee is reactivated", which a reader could take to cover contact reactivation too.
- Check was not required and was not run. Browser behaviour for this feature is covered only by `spec/system/client_contacts_spec.rb`, which passed.

## Try it now

Run or do:

Start the app with `bin/dev`, then open http://localhost:3000/rails/mailers/invitation_mailer/client_invitation and http://localhost:3000/rails/mailers/invitation_mailer/client_access_notice

Expected:

The first shows the subject "You're invited to the TechDrive client portal" and the body "Avery Admin has invited you to the TechDrive client portal for Acme Ltd", with a link to `/invitations/…` and "This link will expire in 7 days." The second shows the subject "You have new access in the TechDrive client portal" and the body "Avery Admin has given you access to Acme Ltd in the TechDrive client portal", with a link to `http://localhost:3000/portal` and no invitation link or expiry line.

This proves:

The new client invitation email renders both of its forms: an invitation link for a pending invitee, and an access notice for someone who already has an account.
