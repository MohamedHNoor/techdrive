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
