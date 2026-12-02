# Findings

> **Generated file.** The findings ledger: review findings raised by `/audit`
> against the work in progress, each with a durable ID, severity (P0-P3), and
> status. `/implement` marks repaired findings `fixed`, a later `/audit` pass
> moves them to `closed`, and `/complete` refuses to land while any P0 or P1
> finding is `open` or `fixed`, then archives resolved findings with the work
> and resets this file.

### F-18 [P2] open - The emailed sign-in code is written to the log by the mail delivery debug dump

**File:** app/services/mfa/send_code.rb:13
**Found:** 2026-10-26 by /audit independent (scope: current; lens: security)
**Why it matters:** The spec's data contract says the code "is never stored, logged, or put in audit metadata or flash". `MfaMailer.code(...).deliver_now` fires Action Mailer's `deliver` notification. Its log subscriber prints `Delivered mail ...` at info level, then the whole encoded message at debug level, including `Your sign-in code is: NNNNNN`. After a full-suite run, `log/test.log` holds 93 such lines with real codes. Development and test log at debug. Production defaults to `RAILS_LOG_LEVEL=info`, so production logs carry the code only when someone raises the level to debug, for example while troubleshooting. Anyone who can read such a log and knows the password can finish an administrator sign-in within the 10-minute lifetime. This is P2 rather than P1 because the default production level does not expose the code.
**Suggested fix:** Deliver at no lower than info level, for example `Rails.logger.silence(Logger::INFO) { MfaMailer.code(session.user, code).deliver_now }`. This keeps the info-level `Delivered mail` line and drops only the debug body dump. Add a spec that attaches a debug-level `StringIO` logger, calls `Mfa::SendCode`, and expects the output to exclude the sent code. No current requirement is lost. Development file delivery under `tmp/mails` still holds the code by design.
**Resolution:**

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
**Resolution:**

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
**Resolution:** Fixed in feature 12 step 1. The upload checks moved into `PublicImage` (`app/models/concerns/public_image.rb`), whose attachment writer refuses any non-blank string with "must be a PNG, JPEG, WebP or GIF image" instead of letting Active Storage look it up. Covered by `spec/models/concerns/public_image_spec.rb` and the forged-string example in `spec/requests/admin/media_assets_spec.rb` (create and update answer 422). Re-reviewed 2026-10-27 by /audit independent (target f3ed1c9): not closed, the repair is incomplete. The writer in `app/models/concerns/public_image.rb:165` refuses only `attachable.present?` strings, so a whitespace-only string (`" "`) is passed to Active Storage, which still calls `find_signed!` and raises `ActiveSupport::MessageVerifier::InvalidSignature`. A scratch request probe (outside the repo) showed `POST /admin/media_assets` with `file: " "` and `POST /admin/services` with `image: " "` both raise (500 in production). Update is safe because the controllers drop a blank value first. Separately, `refused_images.delete(name)` on a nil assignment lets `Service#drop_image` clear the refusal, so `PATCH /admin/services/:id` with `image: "garbage"` and `remove_image: "1"` answers 302 and removes the image instead of 422. Suggested repair: refuse every String except `""` (for example `attachable.is_a?(String) && attachable != ""`), keep a refusal until a real upload is assigned, and add whitespace and remove-plus-string examples.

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
**Resolution:**

### F-27 [P3] fixed - The homepage hero never shows its image, but admin and the content script still treat it as shown

**File:** app/views/public/pages/_section.html.erb:3 (also app/views/admin/page_sections/_form.html.erb:32, db/content/populate.rb:96)
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** `demo = section.kind == "hero" && section == @hero_section` makes the first homepage hero always render the interactive demo. Its `media_asset` is still eager-loaded but never displayed. That matches spec step 4 ("demo ... in place of the hero artwork"). However, the section form still says the image is "Shown on desktop screens only", and `PageSection::KIND_DESCRIPTIONS["hero"]` still says "an image shown on desktop". So a content manager who picks an image for the homepage hero sees nothing change. `db/content/populate.rb` also creates the "Nodeva coding laptop" media asset and attaches it to the homepage hero, where it never appears. No data is exposed or lost; the problem is a misleading admin contract.
**Suggested fix:** Update the hero form hint and kind description to say the image is used only on supporting pages, because the homepage shows the demo. Optionally, stop attaching the hero image in `populate.rb`. No current requirement is lost.
**Resolution:** Fixed by fix/hero-image-hint-and-footer-docs: the hero image hint and the hero kind description now say the homepage hero shows the interactive demo and the image appears only on other pages; the content script no longer creates or attaches the homepage hero artwork, and `nodeva-hero.jpg` and its README entries are removed. Awaiting `/audit` to close.

### F-28 [P3] fixed - The design system doc still lists footer links in the footer

**File:** docs/design-system.md:198
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** The `RetireFooterContent` migration deletes footer links and restricts `navigation_links.location` to `header`. The layout now renders only contact, social, legal and sign-in content in the footer. The public layout list in the design doc still reads "Footer: footer links, contact details, social links from `site_settings`, legal links". This is the only remaining stale footer line in the doc. `docs/database-schema.md` and `docs/decisions.md` were updated.
**Suggested fix:** Replace the line with the slim-bar contract: copyright, published legal pages, sign in/out, plus contact (phone, address) and social columns when set. No current requirement is lost.
**Resolution:** Fixed by fix/hero-image-hint-and-footer-docs: the design-system footer line now describes the slim bar (copyright, published legal pages, sign in or out) with contact and social columns only when set. Awaiting `/audit` to close.

### F-31 [P3] open - The JSON-LD helper comment misstates how stored text is escaped

**File:** app/helpers/seo_helper.rb:3
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** The comment reads "to_json escapes <, > and & as < and friends". The `\u003c` escape sequence was lost, so the comment now says `<` is escaped as `<`. This is the only explanation of the script-context escaping that keeps stored text inside the JSON-LD block. A future editor could read it as "no escaping happens" or drop `json_escape` as redundant. The code is correct: `json_escape(data.to_json)` escapes `<`, `>`, `&`, U+2028 and U+2029, and the `</script>` request spec proves it.
**Suggested fix:** Reword the comment, for example "json_escape turns <, > and & into `<`-style escapes so stored text cannot close the script element". No current requirement is lost.
**Resolution:**
