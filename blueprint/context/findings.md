# Findings

> **Generated file.** The findings ledger: review findings raised by `/audit`
> against the work in progress, each with a durable ID, severity (P0-P3), and
> status. `/implement` marks repaired findings `fixed`, a later `/audit` pass
> moves them to `closed`, and `/complete` refuses to land while any P0 or P1
> finding is `open` or `fixed`, then archives resolved findings with the work
> and resets this file.

### F-19 [P3] open - The challenge says a code was emailed when none was sent for this session

**File:** app/views/mfa/challenges/show.html.erb:12, app/controllers/concerns/authentication.rb:39
**Found:** 2026-10-26 by /audit independent (scope: current; lens: quality)
**Why it matters:** The gate redirects any pending administrator session to the challenge, but only `SessionsController#create` sends a code. Two reachable sessions become pending without one. The first is every administrator session that already exists when this ships, since `mfa_verified_at` is nil and there is no migration. The second is a staff session whose user is promoted to administrator. In both cases the page says "We emailed a 6-digit code to ...", but no email exists. Any entry returns "That code has expired. Send a new code." The admin can recover with "Send a new code" (`mfa_code_sent_at` is nil, so the 1-minute check passes), but the first message is wrong, and they may wait for an email that never comes.
**Suggested fix:** In the view, show the "We emailed..." hint only when `Current.session.mfa_code_sent_at` is present. Otherwise show "Send a code to your email address to continue." Add a request spec for a pending session with no code. No current requirement is lost.
**Resolution:**

### F-20 [P3] open - A failed profile save empties the top-bar account link

**File:** app/controllers/accounts_controller.rb:10, app/views/layouts/shared/_app_shell.html.erb:46
**Found:** 2026-10-27 by /audit independent (scope: current; lens: quality)
**Why it matters:** `AccountsController#update` assigns the submitted attributes to `Current.user` itself. When validation fails, the 422 page renders the layout with that same in-memory object, so a blank name makes the top bar render `<a title="Your account" href="/account"></a>`, a link with no visible text. A probe request spec confirmed this. Nothing is saved and the link still has a title, so the effect is cosmetic and limited to the error page. `Account::PasswordsController` already avoids the same problem by reloading the user for the other form.
**Suggested fix:** Update a separate instance, for example `@user = User.find(Current.user.id)`, or render the header from the persisted value (`Current.user.name_was` / a reload). Add an assertion to the "refuses a blank name" request spec that the header link still reads "Sam Staff". No current requirement is lost.
**Resolution:** Re-examined 2026-12-05 by /audit independent (target d97cf00): still open. The top-bar account link was removed, but `AccountsController#update` still updates `Current.user` in place, and the sidebar person link that replaced it (`app/views/layouts/shared/_app_shell.html.erb:35-38`) renders `initials(Current.user.name)` and the name, so a blank-name 422 shows an empty avatar and name there instead.

### F-21 [P3] open - Two guarded behaviours have no regression spec: the MFA gate on /account and a side-effect-free cable connect

**File:** spec/requests/account_spec.rb:1, spec/channels/application_cable/connection_spec.rb:1
**Found:** 2026-10-27 by /audit independent (scope: current; lens: tests)
**Why it matters:** The pages are new top-level controllers that inherit the global `require_mfa_verification` gate. A probe request spec confirmed that an administrator with a pending code is redirected to the challenge from `GET /account`, `GET /account/sessions`, `PATCH /account` and `PATCH /account/password`. No spec in the suite locks this in, so a later `skip_before_action` or a controller base-class change would go unnoticed. The spec also requires that connect records no activity, and the code does not, but no example asserts that `last_active_at` stays unchanged or that a rejected expired session is not deleted.
**Suggested fix:** Add one request example that signs an admin in with `mfa: false` and expects each account route to redirect to `mfa_challenge_path`. Add one connection example that connects a session with an older `last_active_at` and expects it unchanged. No current requirement is lost.
**Resolution:**

### F-22 [P3] open - A forged string in the media `file` field raises an unhandled InvalidSignature (500)

**File:** app/controllers/admin/media_assets_controller.rb:56
**Found:** 2026-10-27 by /audit independent (scope: current; lens: security)
**Why it matters:** `media_asset_params` permits `file` as a scalar, so a crafted form post can send a string. Active Storage treats it as a signed blob id and calls `find_signed!` while assigning, before `MediaAsset#new_file_type` can refuse it. A scratch request probe (run outside the repo and then deleted) showed that `POST /admin/media_assets` and `PATCH /admin/media_assets/:id` with `file: "garbage"` raise `ActiveSupport::MessageVerifier::InvalidSignature`. Test mode uses `show_exceptions = :rescuable` and still raised, so the exception is not mapped and production answers 500 instead of 422 with the form errors. Only an authorized content user can reach this, and nothing is stored. A valid signed id from another image is still refused correctly, as the existing spec shows.
**Suggested fix:** Accept only an uploaded file before assigning. In `media_asset_params`, drop `file` unless it is an `ActionDispatch::Http::UploadedFile`. Alternatively, rescue `ActiveSupport::MessageVerifier::InvalidSignature` in `create`/`update` and add the existing "must be a PNG, JPEG, WebP or GIF image" error. Add a request example that posts a garbage string. No current requirement is lost.
**Resolution:** Fixed in feature 12 step 1. The upload checks moved into `PublicImage` (`app/models/concerns/public_image.rb`), whose attachment writer refuses any non-blank string with "must be a PNG, JPEG, WebP or GIF image" instead of letting Active Storage look it up. Covered by `spec/models/concerns/public_image_spec.rb` and the forged-string example in `spec/requests/admin/media_assets_spec.rb` (create and update answer 422). Re-reviewed 2026-10-27 by /audit independent (target f3ed1c9): not closed, the repair is incomplete. The writer in `app/models/concerns/public_image.rb:165` refuses only `attachable.present?` strings, so a whitespace-only string (`" "`) is passed to Active Storage, which still calls `find_signed!` and raises `ActiveSupport::MessageVerifier::InvalidSignature`. A scratch request probe (outside the repo) showed `POST /admin/media_assets` with `file: " "` and `POST /admin/services` with `image: " "` both raise (500 in production). Update is safe because the controllers drop a blank value first. Separately, `refused_images.delete(name)` on a nil assignment lets `Service#drop_image` clear the refusal, so `PATCH /admin/services/:id` with `image: "garbage"` and `remove_image: "1"` answers 302 and removes the image instead of 422. Suggested repair: refuse every String except `""` (for example `attachable.is_a?(String) && attachable != ""`), keep a refusal until a real upload is assigned, and add whitespace and remove-plus-string examples. Re-examined 2026-12-05 by /audit independent (target d97cf00): both reachable paths are gone, because step 15 deleted `Admin::MediaAssetsController` and `Admin::ServicesController` and their routes. The writer in `app/models/concerns/public_image.rb` is unchanged, so the defect stays latent for any future upload screen. Status left `open` for the owner to close or accept.

### F-23 [P3] open - The first settings save stores empty strings and audits untouched fields as changed

**File:** app/controllers/admin/settings_controller.rb:11
**Found:** 2026-10-27 by /audit independent (scope: current; lens: quality)
**Why it matters:** The spec requires a `settings.changed` row that lists only the changed keys. The settings form submits every field, and blank text fields are assigned as `""` over the seeded `nil` values, so ActiveRecord sees them as changed. A scratch probe (run outside the repo and then deleted) submitted the untouched form with only the agency name edited. The audit row listed `agency_name, tagline, contact_email, phone, address, footer_text, default_seo_title, default_seo_description`, and `tagline` and `contact_email` were stored as `""` instead of NULL. Later no-op saves are correct, which is why the existing "no change" spec passes. The effect is a noisy first audit row and mixed `""`/NULL values that later public rendering must treat as blank.
**Suggested fix:** Normalize the optional string and text attributes to `nil` when blank, for example `normalizes :tagline, :phone, :address, :footer_text, :default_seo_title, :default_seo_description, with: -> { it.strip.presence }`, and make `contact_email` use `it.strip.downcase.presence`. Add a request example that saves the untouched form after `SiteSetting.instance` and expects only the edited key in the audit row. No current requirement is lost.
**Resolution:**

### F-25 [P3] open - Every section stores an empty Action Text row, even kinds that never use a body

**File:** app/models/page_section.rb:96 (also app/models/concerns/cms_rich_text.rb:13)
**Found:** 2026-10-27 by /audit independent (scope: current; lens: quality, performance)
**Why it matters:** `has_rich_text :body` defines a `body` reader that builds an `ActionText::RichText` record when none exists, and the association autosaves it. Both `unused_fields_are_blank` (`body&.body.present?`) and the `cms_rich_text` validation (`public_send(name)&.body`) call that reader on every validation. As a result, saving a section of any of the eight kinds that have no body still inserts an empty `action_text_rich_texts` row. A scratch probe (rolled back) showed one row added when a `services` section was created. The cost is one wasted insert and row per section, plus a misleading "body exists" state for later public rendering (feature 15) and any eager loading. It is harmless today.
**Suggested fix:** Read the association without building it: use `rich_text_body&.body` in `PageSection#unused_fields_are_blank`, and `public_send("rich_text_#{name}")&.body` in the `cms_rich_text` validation. Add a model example that a `services` section saves without creating an `ActionText::RichText`. No current requirement is lost.
**Resolution:**

### F-26 [P3] open - The authorization doc's CMS screen and audit lists omit services

**File:** docs/authorization.md:116 (also docs/authorization.md:275)
**Found:** 2026-10-27 by /audit independent (scope: current; lens: quality)
**Why it matters:** Spec step 5 asks to update the authorization doc's CMS route list where it lists screens. The permission matrix row still reads "CMS content: pages, sections, navigation links, media library, publishing and ordering", and the audit catalogue says `content.published` / `content.unpublished` cover "pages, sections and navigation links", although this feature adds `/admin/services` under `Admin::ContentPolicy` and audits service publication with `type: "Service"`. The code is correct; the documented contract drifts from it.
**Suggested fix:** Add services to both lists in `docs/authorization.md`. No current requirement is lost.
**Resolution:** Re-examined 2026-12-05 by /audit independent (target d97cf00): the CMS screens and `Admin::ContentPolicy` were removed, and `docs/authorization.md:116` now says so, so the missing screen list no longer misleads. The audit catalogue near line 275 still lists `content.published` / `content.unpublished` without services. Status left `open` for the owner to close or accept.

### F-31 [P3] open - The JSON-LD helper comment misstates how stored text is escaped

**File:** app/helpers/seo_helper.rb:3
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** The comment reads "to_json escapes <, > and & as < and friends". The `\u003c` escape sequence was lost, so the comment now says `<` is escaped as `<`. This is the only explanation of the script-context escaping that keeps stored text inside the JSON-LD block. A future editor could read it as "no escaping happens" or drop `json_escape` as redundant. The code is correct: `json_escape(data.to_json)` escapes `<`, `>`, `&`, U+2028 and U+2029, and the `</script>` request spec proves it.
**Suggested fix:** Reword the comment, for example "json_escape turns <, > and & into `<`-style escapes so stored text cannot close the script element". No current requirement is lost.
**Resolution:**

### F-32 [P3] open - The "Manage content" staff permission still promises website editing that no longer exists

**File:** app/helpers/staff_members_helper.rb:5
**Found:** 2026-12-05 by /audit independent (scope: current; lens: quality)
**Why it matters:** Step 15 removed every website content screen and `Admin::ContentPolicy`, and `docs/authorization.md:116` says the `can_manage_content` flag "stays, unused". The Team screens still offer the flag with the hint "Edit website pages, services, portfolio, testimonials, FAQs, navigation and media." An administrator can grant it believing the staff member can now edit the site, but the flag opens nothing. The other not-yet-active flags say so ("Takes effect with projects", "Takes effect with reports"). No access is widened; the problem is a misleading admin contract.
**Suggested fix:** Change the hint to follow the other flags, for example "Edit website content. Takes effect when content screens return." No current requirement is lost.
**Resolution:**

### F-33 [P3] open - The design docs still describe the removed homepage demo

**File:** docs/design-system.md:206 (also design.md:40, app/models/page.rb:1)
**Found:** 2026-12-05 by /audit independent (scope: current; lens: quality)
**Why it matters:** Spec steps 4 and 7 ask the docs to describe V2 and nothing to describe the old look. The "Hero sections on supporting pages" bullet in `docs/design-system.md` (lines 206-215) still reads "(`public/pages/_demo`) with clearly labelled example data, shown at every width" and mentions a "facts row", although `_demo` was deleted and the supporting-page hero has neither. The motion line in `design.md:40` still says "the demo rows stagger in"; the CSS now animates the hero copy and the live-projects panel (`public-site.css:721-725`). The `Page` model comment still says "content managers edit the title, SEO fields and sections", though no screen can since step 15. The code is right; the written contract drifts from it.
**Suggested fix:** Reword the supporting-page hero bullet to the current markup (ink band, heading, subheading, actions, and a framed image on desktop when a media asset is attached). In `design.md`, say the hero copy and the live-projects panel arrive once. In the `Page` comment, say the rows change through `db/content/populate.rb` and migrations. No current requirement is lost.
**Resolution:**

### F-35 [P3] open - Step 7 left a stale sitemap comment and a legal-pages helper that fetches rows nobody reads

**File:** app/controllers/public/sitemaps_controller.rb:3 (also app/helpers/application_helper.rb:35-40)
**Found:** 2026-12-07 by /audit independent (scope: current; lens: quality)
**Why it matters:** The sitemap comment says "the legal pages answer 404 as drafts, so only published ones are". Since step 7 (ADR-030), a draft or missing legal page answers 200 with a `noindex` notice, so drafts stay out of the sitemap because they are not indexable, not because they are missing. A future editor could trust the comment and treat a draft legal link as a dead end. `public_legal_pages` still selects and sorts the titles and slugs of both privacy and terms, but its only remaining caller (`app/views/public/enquiries/new.html.erb:57`) only checks whether privacy is published, because the footer now hardcodes its three links. The code behaves correctly; only the comment and the helper's shape drift from it.
**Suggested fix:** Reword the comment, for example "the legal pages always answer, but an unpublished one is a noindex notice, so only published ones are listed". Replace the helper with a single-purpose memoized check such as `privacy_policy_published?` (`Page.published.exists?(slug: "privacy")`) and use it in the form. No current requirement is lost.
**Resolution:** Re-examined 2026-12-07 by /audit independent (target adc8bf2): still open. `app/controllers/public/sitemaps_controller.rb:3-4` still says the legal pages "answer 404 as drafts", and `public_legal_pages` (`app/helpers/application_helper.rb:38-40`) still plucks the titles and slugs of both privacy and terms for its one caller, which only checks for a published privacy page (`app/views/public/enquiries/new.html.erb:57`).

### F-37 [P3] open - The client list and Contacts tab have no spec that fails when their single-query loading is removed

**File:** spec/requests/admin/client_organizations_spec.rb:13 (also spec/requests/admin/client_organization_contacts_spec.rb:17, app/models/client_organization.rb:12, app/controllers/admin/client_organizations/contacts_controller.rb:9)
**Found:** 2026-12-07 by /audit independent (scope: current; lens: tests, performance)
**Why it matters:** `blueprint/context/coding-standards.md` (Database) says a collection spec should fail when the preload is removed, for example by counting queries. `spec/requests/admin/staff_members_spec.rb:66` already does this for the Team list. This feature's spec also asks for the list's contact count as one subquery, and for the Contacts tab to run "with no per-row query". Both pages meet that today. A scratch request probe (outside the repo, then deleted) counted 4 queries for the list and 7 for the Contacts tab with one row each, and the same counts with four rows each. But no example would notice a regression of either kind: `with_contacts_count` replaced by a per-row `organization_memberships.active.count`, or `preload(:user)` dropped from the contacts query. The existing examples assert only the rendered text.
**Suggested fix:** Add one example to each request spec, following `spec/requests/admin/staff_members_spec.rb:66`. Count the non-schema, non-cached queries for one row and for several, and expect the counts to be equal. No current requirement is lost.
**Resolution:** Re-examined 2026-12-09 by /audit independent (target 241fb10): still open. Feature 17b added the invite button and a per-row edit link to the Contacts tab. The rows still read only the preloaded user (`app/controllers/admin/client_organizations/contacts_controller.rb:14`), so no per-row query was added, but neither `spec/requests/admin/client_organization_contacts_spec.rb` nor `spec/requests/admin/client_organizations_spec.rb` counts queries yet.

### F-38 [P3] open - The pending-account re-invite example never checks the new membership, its audit row or the email

**File:** spec/services/clients/invite_spec.rb:108
**Found:** 2026-12-09 by /audit independent (scope: current; lens: tests)
**Why it matters:** Spec step 2 asks the service spec to cover each email case "with the right users, memberships, audit rows and enqueued mail". The pending-account example asserts only the moved sent time, the dead old token, the working new token and the `user.invited` row. It never checks that a membership was created in the inviting organisation with the submitted role, flags and `invited_by`. It also never checks that the account kept its own name ("Pat Pending", not the submitted "Casey Client"), that the `organization_membership.changed` "added" row was written, or that a `client_invitation` email was enqueued. No request or system spec covers this path either: the request specs invite a new address and an accepted account, and the system spec invites a new address. This is the one case that silently kills the person's earlier link. A regression that dropped its membership or its email would pass the suite. The code is correct today.
**Suggested fix:** Add assertions to that example that mirror the accepted-account example. Check that `invitation.membership` is persisted with `client_organization: organization`, `invited_by: admin` and the submitted flags, and that `pending.reload.name` is still "Pat Pending". Check for one `organization_membership.changed` row with `change: "added"`, and wrap the save in `have_enqueued_mail(InvitationMailer, :client_invitation).exactly(:once)`. No current requirement is lost.
**Resolution:**

### F-41 [P3] open - The lead page queries and builds its assignment choices in the view

**File:** app/views/admin/leads/show.html.erb:44 (also app/controllers/admin/leads_controller.rb:25 and :32)
**Found:** 2026-12-10 by /audit independent (scope: current; lens: quality)
**Why it matters:** No other view in `app/views` queries a model directly. Each controller loads the records and the view renders them, and this feature's own lead list does the same: `Admin::LeadsController#index` builds `@assignees` from `User.assignable`. The lead page instead runs `User.assignable.pluck(:name, :id)` in the template. The F-39 rule that lists a deactivated assignee as "<name> (no longer active)" also sits there, as ERB logic. As a result, the two assignee pickers in one feature are built in two different places, and the one with a behaviour rule lives in the template. The behaviour is correct and covered by request specs, so this is consistency only.
**Suggested fix:** In `Admin::LeadsController#show`, when `policy([ :admin, Lead ]).assign?` and the lead is current, build `@assignees` from `User.assignable.pluck(:name, :id)`. Put the no-longer-active assignee first when they are missing, the same way `index` builds its list. The view then renders `@assignees` and keeps only the `if @assignees` check. The existing request examples keep the behaviour pinned. No current requirement is lost.
**Resolution:**

### F-43 [P3] open - No spec fails when the reminder job's re-check under the row lock is removed

**File:** spec/jobs/follow_up_reminder_job_spec.rb:13 (also app/jobs/follow_up_reminder_job.rb:20)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: tests)
**Why it matters:** Acceptance criterion 2 is that a reminder reaches its assignee once. `remind` keeps that promise by locking the row through `due(now)`, so a follow-up that another run claimed, or that someone completed, after this run listed it is skipped. The committed code is correct. A scratch job probe (outside the repo, then deleted) marked the candidate claimed between the listing and the lock, and the job sent nothing. But every example in the job spec reaches `remind` only with a candidate that is still valid, because the listing query already leaves out claimed, done and archived rows. A scratch mutation, loaded only into the test process, changed the lock query to `FollowUp.lock.find_by(id: id)`. All 10 job examples still passed, and the same probe then recorded a second delivery. A later refactor could therefore drop the guard that keeps overlapping or retried runs from emailing twice, and the suite would not notice.
**Suggested fix:** Add one job example that makes the candidate stale between listing and locking. For example, on a job instance, `allow(job).to receive(:due).and_wrap_original` so that its second call (the one inside `remind`) first sets `reminder_sent_at` with `update_columns`, then returns the original relation. Run `job.perform` and expect no `email_deliveries` row. A second case can set `completed_at` and `completed_by_id` the same way. No current requirement is lost.
**Resolution:** Re-examined 2026-12-12 by /audit independent (target 3fa6907): still open. `app/jobs/follow_up_reminder_job.rb` and its spec did not change in step 6. The same scratch mutation (the lock taken through `FollowUp.lock.find_by(id: id)`), loaded only into the test process, still passes all 10 job examples. Re-examined 2026-12-12 by /audit independent (fresh subagent, target 84527f9): still open. Neither `app/jobs/follow_up_reminder_job.rb` nor `spec/jobs/follow_up_reminder_job_spec.rb` changed in step 7. In a scratch job probe (outside the repo, then deleted), the candidate was marked done between the listing and the lock, and the job sent nothing. So the guard works, but still no example in the job spec exercises it.

### F-44 [P3] open - No spec fails when the lead page's follow-up preload is removed

**File:** app/controllers/concerns/admin/lead_page.rb:13 (also spec/requests/admin/leads/follow_ups_spec.rb:124)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: tests, performance)
**Why it matters:** `blueprint/context/coding-standards.md` (Database) says a collection spec should fail when its preload is removed. `prepare_lead_page` preloads `assigned_to` and `completed_by` for both follow-up lists, and the partial reads both names for every item. The committed preload works. A scratch request probe (outside the repo, then deleted) counted 11 queries for one pending follow-up and 12 for seven follow-ups involving four people. The extra query is the completer preload, which runs once done items exist. With the `includes` removed by a scratch mutation loaded only into the test process, the same page took 14 queries, one more for each extra person. All 138 examples in the lead, follow-up, completion, notes, My follow-ups and system specs still passed. The existing lead-page query-count example (`spec/requests/admin/leads_spec.rb:512`) creates no follow-ups. Both lists are unpaginated, and done follow-ups accumulate on a lead. This is the same gap that 18/F-40 closed for the timeline.
**Suggested fix:** Add a query-count example modelled on `spec/requests/admin/leads_spec.rb:512`. Use a baseline with one pending and one done follow-up for someone other than the signed-in user, so both preload queries are already counted. Then add pending and done follow-ups assigned to and completed by other users, and expect the same count. No current requirement is lost.
**Resolution:** Re-examined 2026-12-12 by /audit independent (target 3fa6907): still open. With the `includes(:assigned_to, :completed_by)` removed from `app/controllers/concerns/admin/lead_page.rb:13` by a scratch mutation loaded only into the test process, all 137 examples in the lead, follow-up, completion, notes and My follow-ups request specs still pass. Re-examined 2026-12-12 by /audit independent (fresh subagent, target 84527f9): still open. Neither `app/controllers/concerns/admin/lead_page.rb` nor any lead-page spec changed in step 7. No request spec counts queries for a lead page that has follow-ups.

### F-45 [P3] open - `Lead#follow_up_assignees` repeats the lead-manager SQL instead of reusing `User.lead_managers`

**File:** app/models/lead.rb:102 (also app/models/user.rb:19)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: quality)
**Why it matters:** The spec asks for one rule for who can be given a follow-up, and the form, the validation and the reminder job do all go through `Lead#follow_up_assignees`. But that method copies the lead-manager condition (`staff_memberships.role = 'admin' OR staff_memberships.can_manage_leads`) as a raw SQL string. `User.lead_managers` already defines the same condition for new-enquiry notifications. If the lead-manager rule changes in one place, for example a new flag, follow-up assignment and reminders would quietly stop matching notifications and `Admin::LeadPolicy::Scope`. The behaviour is correct today and covered by the model specs, so this is consistency only.
**Suggested fix:** Use `User.lead_managers.or(User.assignable.where(id: assigned_to_id))`. In the test environment this generates the same SQL as the current method: the same join, the same active checks and the same order by name, so it is still one query. No current requirement is lost.
**Resolution:** Re-examined 2026-12-12 by /audit independent (target 3fa6907): still open. `Lead#follow_up_assignees` (`app/models/lead.rb:101-103`) still repeats the condition from `User.lead_managers` (`app/models/user.rb:19`) as raw SQL. Re-examined 2026-12-12 by /audit independent (fresh subagent, target 84527f9): still open. Neither `app/models/lead.rb` nor `app/models/user.rb` changed in step 7.

### F-48 [P3] open - No spec fails when Mark done is shown on an archived lead's follow-ups

**File:** app/views/admin/leads/_follow_ups.html.erb:46 (also spec/requests/admin/leads/follow_ups_spec.rb:86, spec/requests/admin/leads/follow_ups/completions_spec.rb:47)
**Found:** 2026-12-12 by /audit independent (scope: current; lens: tests)
**Why it matters:** Step 2 says each open follow-up's "Mark done" button is "hidden on an archived lead". This matches the archived lead's missing add form and the server's refusal. The partial does it with `policy([ :admin, FollowUp ]).complete? && !@lead.archived?`. No example renders an archived lead's page with a pending follow-up. The create spec's archived example checks only that the add form is gone, on a lead with no follow-ups. The completion spec's archived example posts directly. A scratch mutation (outside the repo, then deleted) put a copy of the partial without `&& !@lead.archived?` on a view path prepended only in the test process. A check example confirmed that the archived lead's page then showed a Mark done button. All 140 examples in the lead, notes, follow-up, completion, My follow-ups and follow-up system specs still passed. The server still refuses the completion with "Restore this lead before changing its follow-ups.", so a regression would only show a button that ends in an alert. The behaviour is correct today.
**Suggested fix:** In the archived example of `spec/requests/admin/leads/follow_ups/completions_spec.rb`, or in the one in `spec/requests/admin/leads/follow_ups_spec.rb`, archive a lead that has a pending follow-up and `get admin_lead_path(lead)`. Expect the "Open follow-ups" list to show the follow-up with no button and no completion form. No current requirement is lost.
**Resolution:**
