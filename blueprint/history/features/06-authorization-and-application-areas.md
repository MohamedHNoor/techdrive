# Feature: Authorization and application areas

**From build-plan:** feature 6
**Build attempt:** 1
**Branch:** feature/authorization-and-application-areas
**Status:** verified

## Goal

Put every page behind the right gate. This feature adds:

- Pundit with default deny (ADR-011).
- The three application areas, each with its own base controller:
  `Public::` at `/`, `Admin::` at `/admin` for staff and administrators, and
  `Client::` at `/portal` for client users.
- Routing by actor after sign-in (staff to `/admin`, clients to `/portal`)
  with safe return-to handling.
- Minimal `ClientOrganization` and `OrganizationMembership` models with the
  rule that staff and client accounts stay separate (ADR-024).
- A shared spec world and a route-walk security spec.

Covers P1-07, P1-10, P1-14 and P1-20 (except the MFA system spec, which
comes with feature 8).

## In scope

- **Pundit:** the `pundit` gem, and `ApplicationPolicy` denying every action
  with an empty scope.
- **`Authorization` concern:** `pundit_user` is `Current.user`.
  `Pundit::NotAuthorizedError` renders 403 in the admin and 404 in the portal.
- **Base controllers:**
  - `Public::BaseController` (no authentication, `public` layout).
  - `Admin::BaseController` (signed in with an active staff membership,
    `admin` layout, `verify_authorized`).
  - `Client::BaseController` (signed in with an active organisation
    membership, `portal` layout, `verify_authorized`).
  - Both Pundit bases also run `verify_policy_scoped` on `index`.
- **Public area:** `Public::PagesController#home` replaces `PagesController`
  and `PagesHelper`. The root route is inside `scope module: :public`.
- **Placeholder dashboards:** `GET /admin` (`Admin::DashboardsController#show`)
  and `GET /portal` (`Client::DashboardsController#show`), each authorized
  through a headless policy.
- **Styleguide:** moves under `Admin::BaseController` and becomes
  administrator-only. It stays local-only.
- **App top bar:** shows the signed-in user's name and a "Sign out" button
  in both areas. Each area's sidebar has its Dashboard link.
- **Sign-in routing:**
  - Staff and administrators go to `/admin`, client users to `/portal`, and a
    user with neither to `/`, with a notice.
  - Return-to accepts only an internal path.
  - A signed-in user who visits `/login` is sent to their area.
- **Client data:** minimal `client_organizations` and
  `organization_memberships` tables and models.
  `audit_logs.client_organization_id` with its foreign key and index, and
  `AuditLog.record!(client_organization:)`.
- **`User` helpers** (`docs/authorization.md` §4.1, `project-plan.md` P1
  §4): `staff?` (renamed from `staff_member?`), `admin?`,
  `staff_can?(flag)`, `client?`, `active?`,
  `active_organization_memberships` and `organization_membership_for(org)`.
- **ADR-024:** a user cannot have both a staff membership and an active
  organisation membership. This is validated on both membership models.
- **Static 403 page:** `public/403.html`, styled like the existing
  `public/404.html`.
- **Specs:** a shared spec world (`spec/support/world.rb`), Pundit policy
  matchers, policy specs, area request specs, and a route-walk spec for every
  `/admin` and `/portal` route.
- **Seeds:** development seeds add one fictional organisation and its owner.

## Out of scope

- The administrator MFA gate in `Admin::BaseController` and the MFA system
  spec (feature 8).
- Staff management screens (feature 7).
- Account settings and the session list (feature 9).
- Full client organisation fields, invitations and `invited_by_id`
  (feature 17).
- Projects, `member_of_project?` and project scopes (feature 24 onward).
- The portal organisation switcher. It filters dashboard content, and the
  placeholder dashboard has nothing to filter yet, so it comes with the real
  portal dashboard (feature 30).
- Admin and portal screens beyond the placeholder dashboards, global search,
  notifications, and a full user-menu dropdown.

## Build loop

`workflow.stepReview` is `feature`: build every step, then present one review
packet. `workflow.checkpointCommits` is `disabled`: there are no commits
between steps. `/complete` creates the single feature commit. Run
`bundle exec rspec` after each step. Tests are a gate for every
logic-bearing step.

## Build steps

- [x] **1. Client organisations, memberships and User helpers.**
  - **`client_organizations`:**
    - `name` (`null: false`).
    - `country` `char(2)` (`null: false`, check `country ~ '^[A-Z]{2}$'`).
    - `default_currency` `char(3)` (`null: false`, check
      `IN ('NZD','USD')`).
    - `status` (`null: false`, default `active`, check
      `IN ('active','inactive','archived')`).
    - Indexes on `lower(name)` and `status`.
  - **`organization_memberships`:**
    - `user_id` and `client_organization_id`, both FK RESTRICT and
      `null: false`.
    - `role` (`null: false`, check `IN ('owner','collaborator')`).
    - `billing_contact` and `approver` (`null: false`, default false).
    - `deactivated_at`.
    - A unique index on `(user_id, client_organization_id)` and an index on
    `(client_organization_id, role)`.
  - **Audit log:** add `audit_logs.client_organization_id`, an FK to
    `client_organizations`, and an index on
    `(client_organization_id, created_at)`. `AuditLog.record!` gains a
    `client_organization:` keyword.
  - **`ClientOrganization`:**
    - Upcase `country` with `normalizes`.
    - The default currency comes from the country on create (A-03: `NZ`
      gives NZD, anything else USD). A currency set explicitly is kept.
    - `enum :status`, validated.
  - **`OrganizationMembership`:**
    - `enum :role`, validated.
    - `active?`.
    - Uniqueness per organisation.
    - An owner always counts as billing contact and approver
      (`billing_contact?`/`approver?` return true for owners), without
      writing those flags.
  - **ADR-024 validations:**
    - `StaffMembership` is invalid when its user has an active organisation
      membership.
    - `OrganizationMembership` is invalid when its user has any staff
      membership.
  - **User helpers:**
    - Rename `staff_member?` to `staff?` (update callers and specs).
    - Add `active?`, `client?` (active user with at least one active
      organisation membership), `staff_can?(flag)` (true for an admin,
      otherwise the active membership's `can_<flag>`; it raises
      `ArgumentError` for an unknown flag), `active_organization_memberships`
      and `organization_membership_for(org)` (active membership or nil).
  - **Factories:** `client_organization` and `organization_membership`
    factories, plus `:client` and `:owner` user traits.

  *Done when* model specs cover the following, and the full suite passes:
  - the currency default for NZ and US, and an explicit currency being kept
  - country format, and enum and check constraints at both model and
    database level
  - membership uniqueness, and owner flag implication
  - both ADR-024 directions
  - every `User` helper, including deactivated users and memberships
  - `record!` with `client_organization:`

- [x] **2. Pundit, base controllers and the public namespace.**
  - Add `pundit` with `bundle add pundit` and record the version it resolves
    to.
  - Create `app/policies/application_policy.rb`. Every query method returns
    false, and `Scope#resolve` returns `scope.none`.
  - Create `app/controllers/concerns/authorization.rb`. It includes
    `Pundit::Authorization`, defines `pundit_user` as `Current.user`, and
    rescues `Pundit::NotAuthorizedError` with `forbidden`. That method
    renders `public/403.html` with status 403 and no layout.
    `ApplicationController` includes the concern.
  - Create `Public::BaseController` (`allow_unauthenticated_access`,
    `layout "public"`).
  - Create `Admin::BaseController`:
    - `layout "admin"`.
    - A `before_action` raises `Pundit::NotAuthorizedError` unless
      `Current.user.staff?`.
    - `after_action :verify_authorized`.
    - `after_action :verify_policy_scoped, only: :index`.
  - Create `Client::BaseController`:
    - `layout "portal"`, the same `after_action` checks, and a
      `before_action` that requires `Current.user.client?`.
    - It overrides `forbidden` to render `public/404.html` with status 404.
  - Create `public/403.html`, matching `public/404.html`.
  - Move `PagesController` and `app/views/pages/home.html.erb` to
    `Public::PagesController` and `app/views/public/pages/home.html.erb`.
    Delete `app/helpers/pages_helper.rb`. Routes become
    `scope module: :public { root "pages#home" }`.

  *Done when* the following specs pass and the existing public-layout,
  smoke and system specs still pass:
  - `spec/policies/application_policy_spec.rb`: every default action denied,
    and the scope empty.
  - `spec/requests/public/pages_spec.rb`: the home page renders signed out.

- [x] **3. Admin and portal dashboards, top bar and styleguide.**
  - Routes: `namespace :admin { root "dashboards#show" }` and
    `namespace :client, path: "portal" { root "dashboards#show" }`.
  - Headless policies:
    - `Admin::DashboardPolicy#show?` is `user.staff?`.
    - `Client::DashboardPolicy#show?` is `user.client?`.
    - `Admin::StyleguidePolicy#show?` and `#update?` are `user.admin?`.
  - Controllers call `authorize :dashboard, :show?` (namespaced through
    `[:admin, :dashboard]` and `[:client, :dashboard]`).
  - Each dashboard shows a page title, the user's name, and an empty state
    saying the area's tools arrive in later features. The portal dashboard
    lists the user's active organisation names.
  - Sidebars:
    - Both areas get a "Dashboard" link through `components/sidebar_nav`.
    - Administrators in local environments also get a "Styleguide" link.
  - Top bar: `_app_shell` gains the signed-in user's name and a "Sign out"
    `button_to logout_path, method: :delete`, both shown only when
    `authenticated?`.
  - Styleguide: `Admin::StyleguidesController` inherits
    `Admin::BaseController`, drops `allow_unauthenticated_access` and the
    feature-6 comment, and authorizes `[:admin, :styleguide]`. Styleguide
    request and system specs sign in as an administrator first. Add a system
    sign-in helper.

  *Done when* the following request specs pass, and the styleguide system
  specs pass while signed in as an administrator:
  - `spec/requests/admin/dashboards_spec.rb`: staff and admin get 200, a
    client gets 403, and signed-out visitors are redirected to `/login`.
  - `spec/requests/client/dashboards_spec.rb`: a client gets 200, and staff
    and an inactive membership get 404.
  - The updated `spec/requests/admin/styleguides_spec.rb`: an admin gets 200,
    staff get 403, and signed-out visitors are redirected.

- [x] **4. Routing by actor after sign-in.**
  - `after_authentication_url` uses the stored return-to path when it is
    internal: a string starting with `/` but not `//`, parsed by `URI` with
    no scheme or host. Otherwise it goes to `admin_root_url` for `staff?`,
    `client_root_url` for `client?`, or `root_url` with the notice "Your
    account has no area to open yet. Contact Nodeva Digital."
  - `request_authentication` stores `request.fullpath`, not `request.url`,
    and still only for GET or HEAD.
  - `SessionsController#new` redirects a signed-in user to the same
    actor-based destination.

  *Done when* `spec/requests/sessions_spec.rb` covers:
  - a staff user landing on `/admin` and a client user on `/portal`
  - a user with no membership landing on `/` with the notice
  - returning to a stored `/admin` path after sign-in
  - a crafted session return-to of `//evil.example/x` or
    `https://evil.example/x` being ignored
  - a signed-in visit to `/login` redirecting to the user's area

  The system spec signs in as staff and lands on the admin dashboard.

- [x] **5. Shared spec world, policy specs and route walk.**
  - `spec/support/world.rb` defines a `world` helper. It lazily builds a
    memoized standard set with fictional names on `example.test`:
    - `admin`, `staff_alex`, `staff_sam`, and `staff_finance`
      (`can_view_finance` and `can_manage_finance`).
    - Organisations `acme` (NZ, NZD) and `globex` (US, USD), each with an
      owner, a collaborator, a billing contact and an approver.
  - `spec/support/pundit.rb` requires `pundit/rspec`.
  - Policy specs for the three headless policies cover every actor in the
    world, plus a deactivated user.
  - `spec/requests/security/route_walk_spec.rb` walks
    `Rails.application.routes.routes`. For every route under `/admin` or
    `/portal`, with required params filled with a random UUID, it checks:
    - Signed out, the request redirects to `/login`.
    - Signed in as a world client, `/admin` routes return 403.
    - Signed in as staff, `/portal` routes return 404.
    - The walk itself fails if it finds no routes.
  - `db/seeds.rb` adds organisation "Example Client Ltd" (NZ) and owner
    `client@example.test` with the development password, idempotently.

  *Done when* the world, policy and route-walk specs pass, the route walk
  fails when an admin controller skips `Admin::BaseController` (shown by
  temporarily making the dashboard inherit `ApplicationController`; removing
  only the staff `before_action` is still caught by the policy, so it is not
  a failing case), `bin/rails db:seed` runs twice cleanly, and the final
  Verify gate below passes.

- [x] **6. Review repair F-07 and the N+1 standard.** Requested by the
  product owner on 2026-10-26.
  - F-07: the route walk also asserts that the controller behind every
    `/admin` route inherits `Admin::BaseController`, and every `/portal`
    route's controller inherits `Client::BaseController`. Without this, a
    controller that keeps its `authorize` call but skips the base gate still
    passes.
  - `blueprint/context/coding-standards.md` Database: replace the "avoid
    N+1" line with a rule that there are no N+1 queries, and say how to
    meet it. Enabling `strict_loading` stays a separate, planned change
    (`docs/architecture.md` §8).

  *Done when* the route walk fails for a controller that inherits
  `ApplicationController` but still calls `authorize` (shown by a temporary
  change), the standard is updated, and the final Verify gate passes.

- [x] **7. Review repairs F-10, F-09 and F-11.** The product owner chose to
  keep `db/schema.rb` on 2026-10-26.
  - F-10: `client_organizations.country` and `default_currency` are `string`
    columns (edited in this feature's unmerged migration), with the existing
    check constraints fixing their format, so `db/schema.rb` records them
    exactly. `docs/database-schema.md` §1 defines `char(2)`/`char(3)` in its
    tables as strings with a format check. `spec/config/schema_format_spec.rb`
    fails if a migration or the database uses a `char(n)` column.
  - F-09: the route walk also fails on any route mounted under `/admin` or
    `/portal` (a route with no verb).
  - F-11: a request spec signs in after a crafted return-to is stored in
    the session, and expects the user's area instead of the external URL.

  *Done when* the test database rebuilt from `db/schema.rb` has the same
  columns as the migrated development database, the new specs pass, and the
  final Verify gate passes.

## Files / areas

- `Gemfile`, `Gemfile.lock` (`pundit`)
- `db/migrate/*_create_client_organizations.rb`,
  `*_create_organization_memberships.rb`,
  `*_add_client_organization_to_audit_logs.rb`, `db/schema.rb`
- `app/models/client_organization.rb`, `organization_membership.rb`,
  `user.rb`, `staff_membership.rb`, `audit_log.rb`
- `app/policies/application_policy.rb`, `app/policies/admin/`,
  `app/policies/client/`
- `app/controllers/concerns/authorization.rb`, `authentication.rb`,
  `application_controller.rb`, `sessions_controller.rb`
- `app/controllers/public/`, `app/controllers/admin/`,
  `app/controllers/client/`; remove `app/controllers/pages_controller.rb`
  and `app/helpers/pages_helper.rb`
- `app/views/public/pages/home.html.erb` (moved),
  `app/views/admin/dashboards/show.html.erb`,
  `app/views/client/dashboards/show.html.erb`,
  `app/views/layouts/shared/_app_shell.html.erb`, `layouts/admin.html.erb`,
  `layouts/portal.html.erb` (sidebar content)
- `public/403.html`, `config/routes.rb`, `db/seeds.rb`
- `docs/authorization.md` §4.1 (helper names as built)
- `spec/support/world.rb`, `pundit.rb`, `authentication_helpers.rb`;
  `spec/policies/`, `spec/requests/admin/`, `spec/requests/client/`,
  `spec/requests/public/`, `spec/requests/security/route_walk_spec.rb`,
  `spec/models/`, `spec/system/`

## Data / contracts

- **Tables:** follow `docs/database-schema.md` §2, minimal P1 columns only.
  All use UUID keys, string enums with check constraints, and RESTRICT
  foreign keys.
- **Actor source:** always `Current.user` from the signed session cookie.
  Never a request parameter.
- **Area gates:**

  | Request | Signed out | Client user | Staff or admin |
  |---|---|---|---|
  | `/admin...` | 302 to `/login` | 403 (`public/403.html`) | allowed, then the policy decides |
  | `/portal...` | 302 to `/login` | allowed, then the policy decides | 404 (`public/404.html`) |
  | `/` public pages | allowed | allowed | allowed |

  A forbidden policy check returns 403 in the admin and 404 in the portal.
- **After sign-in:**
  1. A stored internal path, if there is one.
  2. Otherwise `/admin` for staff, or `/portal` for clients.
  3. Otherwise `/` with the "no area" notice.

  Only `request.fullpath` from a GET or HEAD request is stored, and it is
  validated again before use.
- **Currency default (A-03):** `NZ` gives `NZD`, and any other country gives
  `USD`. It is applied only when no currency was given.
- **ADR-024:** staff and client memberships exclude each other. The check is
  on the model, and both models enforce it.

## Testing

- **Model specs:** client organisation, organisation membership,
  `StaffMembership` (ADR-024), the `User` helpers, and `AuditLog`.
- **Policy specs:** use the `pundit/rspec` matchers.
- **Request specs:** per area, sessions routing, and the route walk.
- **System specs:** the updated styleguide, components, forms and feedback
  specs (now signed in), plus sign-in landing on the admin dashboard.

Final gate:

- `bundle exec rspec`
- `bin/rubocop`
- `bin/brakeman --no-pager`

## Notes for the AI

- Portal policies are namespaced (`Client::`) and called with arrays such as
  `authorize [:client, :dashboard], :show?`. Admin policies use `[:admin,
  ...]`. Keep each one small.
- Never use `Model.find(params[:id])` in `Admin::` or `Client::`
  controllers. No such lookups exist yet; leave a short comment in each base
  controller pointing to `docs/authorization.md` §1.
- Render user-supplied names (user, organisation) only through ERB escaping.
- The "Sign out" button in the app top bar replaces nothing. The public
  footer's sign-in and sign-out control stays.
- Keep the dev layout previews unauthenticated; they are a local-only tool.
- If `bundle add pundit` changes other gems, stop and report it.

## Decisions

These are reversible choices made from the documents. Each is noted here so
the reviewer can see it:

1. A signed-in user with no active area lands on `/` with a notice, and is
   not signed out. No document covers this case, and it can only happen to
   an account whose memberships were all deactivated.
2. Staff visiting `/portal` get 404 and clients visiting `/admin` get 403,
   following `docs/authorization.md` §1.6 and §4.4. Neither is redirected to
   their own area.
3. The organisation switcher waits for feature 30 (see Out of scope).
4. `staff_member?` is renamed to `staff?`, as `docs/authorization.md` §4.1
   names it.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":19777,"specSha256":"c8f7f0f158923bcf109f33ef4f80de2803d3ef411522f3d28fdb7068140248bf","branch":"refs/heads/feature/authorization-and-application-areas","head":"aeae668d34da3f6c5d358610c5da87b93e93458f","baseRef":"refs/heads/main","baseCommit":"0e89ee2c037d3374b6ac63fc056bb99537ed03bc","sourceTree":"c916aa864c29d94866cfe07a2127dc7f09a34df2","landing":"local-merge","absentOptional":[]} -->

## Findings

### 6/F-07 [P2] closed - The route walk does not catch an admin controller that skips `Admin::BaseController`

**File:** spec/requests/security/route_walk_spec.rb:25
**Found:** 2026-10-26 by /audit independent (scope: current; lens: tests, security)
**Why it matters:** Step 5's Done-when says the walk fails when the dashboard is made
to inherit `ApplicationController`. Reproduced on a scratch copy of the target commit:
with that change, all route-walk examples still pass. The client still gets 403, but
from `Admin::DashboardPolicy` through `ApplicationController#forbidden`, not from the area
gate. Only the two sidebar assertions in `spec/requests/admin/dashboards_spec.rb` failed.
So the walk only catches an admin bypass when the controller also skips `authorize`
or uses a policy that admits clients. A future admin controller that inherits
`ApplicationController` would also lose `require_staff`, `verify_authorized` and
`verify_policy_scoped` without any spec noticing. The portal side is caught: a staff
user then gets 403 instead of 404.
**Suggested fix:** In the walk, also assert that each route's controller
(`"#{route.defaults[:controller]}_controller".camelize.constantize`) is a subclass of
`Admin::BaseController` for `/admin` routes and of `Client::BaseController` for `/portal`
routes. Keep the status checks. No current requirement is lost.
**Resolution:** The route walk now also asserts that each `/admin` route's controller inherits `Admin::BaseController` and each `/portal` route's controller inherits `Client::BaseController` (`spec/requests/security/route_walk_spec.rb`). With `Admin::DashboardsController` inheriting `ApplicationController` but still calling `authorize`, the walk fails on "serves /admin through Admin::BaseController (admin/dashboards)".
Closed 2026-10-25 by /audit independent (fresh subagent): re-verified on a throwaway `git archive`
copy of 09c87dd. With `Admin::DashboardsController < ApplicationController` (still calling
`authorize`), `spec/requests/security/route_walk_spec.rb` reports 14 examples, 1 failure
("serves /admin through Admin::BaseController (admin/dashboards)"). With
`Client::DashboardsController < ApplicationController`, it reports 2 failures (inheritance and
the staff 404). Unmodified, 14 examples pass. The repair adds no new defect; the separate gap
for mounted apps is recorded as F-09.

### 6/F-09 [P3] closed - The route walk silently skips apps mounted under `/admin` or `/portal`

**File:** spec/requests/security/route_walk_spec.rb:8
**Found:** 2026-10-25 by /audit independent (scope: current; lens: tests, security)
**Why it matters:** The walk keeps only routes where `route.verb.present?`. A `mount` route has a
blank verb, so it is dropped before either the status checks or the inheritance check run.
Reproduced on a throwaway copy of 09c87dd: adding
`mount ->(env) { [200, {}, ["open"]] }, at: "/admin/open"` left the walk at 14 examples,
0 failures, while a signed-out `GET /admin/open` returned 200. Step 5 says the walk covers
every route under `/admin` or `/portal`. No mount exists today, so nothing is reachable now, but
an admin engine (for example a jobs dashboard) is the typical next addition and would bypass
the whole gate without any spec noticing.
**Suggested fix:** In the walk, fail when an `/admin` or `/portal` route has a blank verb or no
`:controller` default, unless it is listed in an explicit, commented allowlist that must be
wrapped in an authenticated constraint. No current requirement is lost.
**Resolution:** The route walk now has "mounts no app under /admin or /portal", which fails for any verb-less (mounted) route in those areas (`spec/requests/security/route_walk_spec.rb`).
Closed 2026-10-26 by /audit independent (fresh subagent): re-verified on a throwaway `git archive`
copy of aeae668. Mounting a Rack lambda at `/admin/open` and `/portal/open` gives 15 examples,
1 failure ("mounts no app under /admin or /portal"). A related probe, `get "/admin/raw"` and
`match "/portal/any", via: :all` both routed to a Rack lambda, gives 4 failures: the mount check
catches the `via: :all` route (blank verb), and the inheritance and status checks catch the
controller-less GET. The unmodified copy passes. The repair adds no new defect.

### 6/F-10 [P2] closed - `db/schema.rb` loses the `char(2)`/`char(3)` column types

**File:** db/schema.rb:40, db/migrate/20261026010000_create_client_organizations.rb:5
**Found:** 2026-10-25 by /audit independent (scope: current; lens: quality)
**Why it matters:** The migration creates `country char(2)` and `default_currency char(3)`, as
the spec and `docs/database-schema.md` §1 and §2 require. The Ruby schema dumper writes them
as `t.string ..., limit: 2/3`. Confirmed with `information_schema.columns`: the development
database (migrated) has `character`, while the test database (loaded from `db/schema.rb` by
`db:test:prepare`) has `character varying`. Any database built with `db:prepare` or
`db:schema:load`, including CI and a fresh production database, therefore differs from the
documented contract, and the specs never run against the specified type. The check
constraints keep the values correct today, so behaviour matches. But every later
`currency char(3)` column in `docs/database-schema.md` will drift the same way.
**Suggested fix:** Decide once, before more currency columns land. Either switch to
`config.active_record.schema_format = :sql` (`db/structure.sql`) so `char(n)` survives, or keep
`string` with the existing check constraints and change `docs/database-schema.md` to `varchar`.
The second choice drops only the documented `char` type, which no code depends on. Either
change needs the product owner's decision.
**Resolution:** Kept `db/schema.rb` (product owner, 2026-10-26). `country` and `default_currency` are now `string` columns with the existing format check constraints, so `db/schema.rb` records them exactly. After `bin/rails db:test:prepare`, the development and test databases list identical columns, and neither has a `character` column; only the printed form of equivalent check expressions differs, as it already did for earlier enum checks. `docs/database-schema.md` §1 now defines its `char(n)` notation as a string with a format check. `spec/config/schema_format_spec.rb` fails if a migration or the database uses `char(n)`.
Closed 2026-10-26 by /audit independent (fresh subagent): built a throwaway database
(`nodeva_review_scratch`, dropped afterwards) with `db:schema:load` from `db/schema.rb` at aeae668
and compared it with the migrated development database for `client_organizations`,
`organization_memberships` and `audit_logs`. `information_schema.columns` (type, length,
nullability, default) and `pg_indexes` are identical. `country` and `default_currency` are
`character varying` in both. `pg_get_constraintdef` differs only in the printed cast form of
equivalent `IN (...)` checks, as it already did for the pre-feature `audit_logs` checks. The
migration is new in this unmerged feature, so editing it does not break the merged-migration
rule. `docs/database-schema.md` §1 and the schema-format spec match. The repair adds no new defect.

### 6/F-11 [P3] closed - The return-to rejection is tested only on the private helper, not through sign-in

**File:** spec/requests/sessions_spec.rb:255
**Found:** 2026-10-25 by /audit independent (scope: current; lens: tests)
**Why it matters:** Step 4's Done-when asks for a crafted session return-to of
`//evil.example/x` or `https://evil.example/x` to be ignored. The spec calls
`SessionsController.new.send(:internal_path, ...)` directly. If `after_authentication_url`
stopped calling `internal_path`, every return-to example would still pass, because the only
end-to-end case stores a valid internal path. The validator itself is correct. Rails also
prefixes path strings with the request host. So this is a confidence gap, not an open redirect.
**Suggested fix:** Add one request example that drives the real sign-in with a bad stored
path. For example, wrap `session` with
`allow_any_instance_of(SessionsController).to receive(:session).and_wrap_original` so that
`return_to_after_authenticating` reads `//evil.example/x`. Then expect the redirect to go to
the user's area. No current requirement is lost.
**Resolution:** `spec/requests/sessions_spec.rb` now injects `//evil.example/x` and `https://evil.example/x` as the stored return-to and signs in through `POST /login`, expecting `admin_root_url`. Both examples fail if `internal_path` accepts every value.
Closed 2026-10-26 by /audit independent (fresh subagent): re-verified on a throwaway `git archive`
copy of aeae668. With `internal_path` returning its argument unchanged, `spec/requests/sessions_spec.rb`
gives 26 examples, 3 failures: both crafted sign-in examples raise
`ActionController::Redirecting::OpenRedirectError`, and the helper example fails. With
`after_authentication_url` skipping `internal_path` entirely (the exact gap this finding
described), both crafted sign-in examples still fail. The injection wraps `session` once and the
value persists in the request session, so it lands before `session.delete` whichever caller
reads it first. The unmodified copy passes. The repair adds no new defect.

## Independent review

**Status:** passed
**Target commit:** aeae668d34da3f6c5d358610c5da87b93e93458f
**Base commit:** 0e89ee2c037d3374b6ac63fc056bb99537ed03bc
**Base ref:** main
**Spec hash:** c8f7f0f158923bcf109f33ef4f80de2803d3ef411522f3d28fdb7068140248bf
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-25T22:27:54Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-25T22:51:28Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `0e89ee2c037d3374b6ac63fc056bb99537ed03bc..aeae668d34da3f6c5d358610c5da87b93e93458f` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `bundle exec rspec`: pass (324 examples, 0 failures on the second full run; the first full run had 20 browser-only failures from one sidebar timeout followed by a dead Chrome session, `InvalidSessionIdError`; `bundle exec rspec spec/system` alone then passed 35/35)
- `bin/rubocop`: pass (115 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 warnings, 0 errors)
- `bin/bundler-audit`: pass (no vulnerabilities found)
- `bin/importmap audit`: pass (no vulnerable packages found)

## Evidence

- Freshness: `HEAD` = aeae668d34da3f6c5d358610c5da87b93e93458f; `git merge-base main HEAD` = 0e89ee2c037d3374b6ac63fc056bb99537ed03bc; spec SHA-256 = c8f7f0f158923bcf109f33ef4f80de2803d3ef411522f3d28fdb7068140248bf (tracked); only `review.md` and `findings.md` differ from the target.
- Reviewed the complete `0e89ee2..aeae668` delta (67 files) against the spec: Pundit default deny and `pundit_user = Current.user` from the signed session cookie; area gates (client on `/admin` 403, staff on `/portal` 404) ordered after `require_authentication`; `verify_authorized` and the index-only `verify_policy_scoped`; return-to (`request.fullpath`, GET/HEAD only, `internal_path`, Rails host prefixing and `raise_on_open_redirects`); ADR-024 validations in both directions; owner flags; A-03 currency default; `audit_logs.client_organization_id` FK and index; ERB escaping; the shared spec world; seeds (development-only guard, `find_or_create_by!` idempotence, by inspection); the N+1 standard.
- Schema parity: a throwaway database built with `db:schema:load` from `db/schema.rb` matched the migrated development database exactly in columns and indexes for `client_organizations`, `organization_memberships` and `audit_logs`; constraint text differs only in equivalent cast printing (F-10).
- Throwaway `git archive` copy of aeae668 (removed afterwards): mounts and Rack endpoints under `/admin` and `/portal` fail the route walk (F-09); weakening or bypassing `internal_path` fails the crafted return-to sign-in examples (F-11); hostile organisation names render escaped on `/portal`; `GET /portal` query count is 6 with 1 or 5 organisations (no N+1), with one duplicated `client?` existence query (F-12); `GET /admin` runs 3 queries.

## Findings

- F-09 [P3] closed (verified on a throwaway copy)
- F-10 [P2] closed (verified by a schema-load comparison)
- F-11 [P3] closed (verified on a throwaway copy)
- F-12 [P3] open - `User#client?` not memoized per request (new)
- F-13 [P3] open - no spec for organisation-name escaping (new)
- F-05, F-06, F-08 [P3] open, unchanged; F-07 [P2] closed, unchanged

## Remaining risk

- Browser specs crashed once in a full run (one timeout in `spec/system/app_layout_spec.rb:28`, then a dead Chrome session); two later runs passed. A possible flake or local Chrome instability; not reproduced.
- `bin/rails db:seed` was not run twice by this reviewer, to avoid mutating the development database; seed idempotence was checked by inspection only.
- ADR-024 remains model-only with a race window (F-08), unreachable until features 7 and 17 add membership write paths.
- `/check` was not run (not required); no manual browser walkthrough of the areas was performed beyond the system specs.

## Try it now

1. Run `bin/rails db:seed` (safe to repeat), then `bin/dev`.
2. Open http://localhost:3000/login and sign in as `staff@example.test` / `development-only-password`. You land on `/admin` with "Welcome, Sam Staff", a Dashboard link in the sidebar, and your name plus **Sign out** in the top bar.
3. Visit http://localhost:3000/portal. Expect the plain 404 page: staff never see the portal.
4. Click **Sign out**, then sign in as `client@example.test`. You land on `/portal`, which lists "Example Client Ltd".
5. Visit http://localhost:3000/admin. Expect the 403 page: "You don't have access to this page."
6. Sign out and sign in as `admin@example.test`. The sidebar now also shows **Styleguide** (local environments only).
7. Sign out, then open http://localhost:3000/admin/styleguide directly. You are sent to `/login`. After signing in as the admin you return to the styleguide.
