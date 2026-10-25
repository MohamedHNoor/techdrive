# Findings

> **Generated file.** The findings ledger: review findings raised by `/audit`
> against the work in progress, each with a durable ID, severity (P0-P3), and
> status. `/implement` marks repaired findings `fixed`, a later `/audit` pass
> moves them to `closed`, and `/complete` refuses to land while any P0 or P1
> finding is `open` or `fixed`, then archives resolved findings with the work
> and resets this file.

### F-05 [P3] open - Password request specs are labelled with the old `/passwords` routes

**File:** spec/requests/passwords_spec.rb:44
**Found:** 2026-10-25 by /audit independent (scope: current; lens: tests)
**Why it matters:** Step 8 moved the token links to `/reset-password/:token/edit`, but the
describe blocks still read `GET /passwords/:token/edit` (line 44) and `PUT /passwords/:token`
(line 79). The examples use `edit_password_path`/`password_path`, so they really hit
`/reset-password`, but the labels misreport which routes are covered. No request spec
asserts the literal `/reset-password` path (the step 8 Done-when names request specs);
only `spec/mailers/passwords_mailer_spec.rb:23-25` pins it through the emailed link.
**Suggested fix:** Rename the two describe blocks to `GET /reset-password/:token/edit` and
`PUT /reset-password/:token`, and add `expect(edit_password_path("t")).to eq("/reset-password/t/edit")`
or a literal-path `get` to one example. No current requirement is lost.
**Resolution:**

### F-06 [P3] open - Email lookups cannot use the `lower(email_address)` index

**File:** db/migrate/20261025031101_create_users.rb:15
**Found:** 2026-10-25 by /audit independent (scope: current; lens: performance)
**Why it matters:** The only email index is the unique expression index on
`lower(email_address)`, as the spec requires. `normalizes` already lowercases the value,
but `User.active.find_by(email_address:)` and `authenticate_by` generate
`WHERE "users"."email_address" = '...'` (confirmed with `to_sql`), which a btree on
`lower(email_address)` cannot serve. Sign-in, the `session.failed` lookup and the
forgot-password request therefore scan `users`. At the current, small user count this is
negligible, so it is a follow-up candidate, not a blocker.
**Suggested fix:** When convenient, add a plain (non-unique) index on `email_address` in a
new migration, keeping the unique expression index for case-insensitive uniqueness. No
current requirement is lost.
**Resolution:**

### F-08 [P3] open - ADR-024 exclusivity is a model-only check with a race window

**File:** app/models/organization_membership.rb:21, app/models/staff_membership.rb:18
**Found:** 2026-10-26 by /audit independent (scope: current; lens: security)
**Why it matters:** Both validations read and then write. Two concurrent transactions,
one creating a staff membership and one an organisation membership for the same user,
can both pass and commit. `update_column`, `insert_all` and `save(validate: false)` also
skip the check. No database constraint backs it. The spec deliberately puts the rule
only in the models, and no screen creates memberships yet (features 7 and 17), so
nothing can reach this today. `user.staff?` is checked before `client?` in `area_url`, so
a user in both states would land in `/admin`.
**Suggested fix:** When feature 7 or 17 adds write paths, lock the user row
(`user.lock!`) inside the membership-creating transaction, or add a database trigger
that rejects the second kind of membership. No current requirement is lost.
**Resolution:**

### F-12 [P3] open - `User#client?` is not memoized per request, so the portal repeats its membership query

**File:** app/models/user.rb:56
**Found:** 2026-10-26 by /audit independent (scope: current; lens: performance, quality)
**Why it matters:** `docs/authorization.md` §4.1 says the `User` role helpers are "memoized per
request". `staff?` and `admin?` read the `staff_membership` that `find_session_by_cookie`
preloads, but `client?` runs `active_organization_memberships.exists?` on every call. A
query-count probe on a throwaway copy showed `GET /portal` running the identical
`SELECT 1 AS one FROM "organization_memberships" ...` twice, once from
`Client::BaseController#require_client` and once from `Client::DashboardPolicy#show?`.
`organization_membership_for` also queries on every call. The count stays flat as organisations
are added, so this is not an N+1 today. But every portal policy will call these helpers, and a
per-record `organization_membership_for` in a later index would become one.
**Suggested fix:** Memoize on the instance, for example
`def client? = @client ||= active? && active_organization_memberships.exists?`, or preload
`organization_memberships` alongside `staff_membership` in `find_session_by_cookie` and answer
both helpers from the loaded records. Reset the value in `reload` if a spec depends on it. No
current requirement is lost.
**Resolution:**

### F-13 [P3] open - No spec covers escaping of organisation names in the portal

**File:** spec/requests/client/dashboards_spec.rb:12, app/views/client/dashboards/show.html.erb:7
**Found:** 2026-10-26 by /audit independent (scope: current; lens: tests, security)
**Why it matters:** The spec's Notes require user and organisation names to render only through
ERB escaping. `spec/requests/admin/dashboards_spec.rb` checks a hostile user name, but nothing
checks the organisation names that the portal joins with `to_sentence`. The view is safe
today: a throwaway probe with `<script>` and `<i>` names showed them escaped. But a later change
to `safe_join`, `raw`, `html_safe` or a helper that returns a `SafeBuffer` would ship unnoticed.
Organisation names will be client-editable from feature 17.
**Suggested fix:** Add one example to `spec/requests/client/dashboards_spec.rb` that names an
organisation `<script>alert(1)</script>` and expects the escaped text and not the raw tag,
mirroring the admin example. No current requirement is lost.
**Resolution:**
