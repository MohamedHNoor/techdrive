# Feature: Contact page, enquiry form and enquiry list

**From build-plan:** feature 16a
**Build attempt:** 1
**Status:** verified
**Branch:** feature/contact-page-enquiry-form-and-enquiry-list

## Goal

A visitor who wants to start a project fills in a form at `/contact` instead of
writing an email. Each enquiry is saved as a lead, with the visitor's consent,
and spam is filtered out without a CAPTCHA. Administrators, and staff allowed
to manage leads, can read every enquiry in the admin area. Emails about
enquiries (an acknowledgement to the visitor and a notification to the agency)
arrive in feature 16b.

## Design reference

No mockup exists for this page. Build it from the public site's existing parts:
the `lp-wrap` container, the `lp-hero` heading pattern from the legal pages
(`public/pages/_page_hero`), the `lp-btn` buttons, and the `TechDriveFormBuilder`
fields with `error_summary`. Follow `docs/design-system.md` for spacing and
type. The public layout is dark (`techdrive-dark`), so form fields must keep AA
contrast on it. The axe check in step 5 enforces this.

## In scope

- **Contact page** `GET /contact`, in the public layout:
  - The heading "Start a project", a short introduction, and the enquiry form.
  - A line offering email instead ("Prefer email? <contact email>"), shown only
    when `SiteSetting.current.contact_email` is present.
- **Enquiry form fields** (PRD §4.5, without the budget field):

  | Field | Label | Required | Notes |
  |---|---|---|---|
  | `contact_name` | Your name | yes | `autocomplete="name"`, max 100 |
  | `email` | Email | yes | `type=email`, `autocomplete="email"`, max 255, valid address |
  | `company_name` | Company (optional) | no | `autocomplete="organization"`, max 150 |
  | `country` | Country | yes | select of the ISO 3166-1 country names; from step 7 a search box inside the open list filters it (the `searchable-select` Stimulus controller) |
  | `service_choice` | What do you need? | yes | select of published services in display order, then "Not sure yet"; prompt "Choose a service" |
  | `timeline` | When would you like to start? | yes | "As soon as possible", "In 1 to 3 months", "In 3 to 6 months", "I'm flexible"; prompt "Choose a timeline" |
  | `description` | Tell us about your project | yes | textarea, max 5,000, hint "What you want to build, who it's for, and anything else we should know." |
  | `consent` | I agree to TechDrive storing these details so it can reply to my enquiry. | yes | checkbox; a "privacy policy" link follows only when the privacy page is published |

- The submit button reads "Send enquiry" and shows "Sending…" while the request
  runs (`data-turbo-submits-with`).
- **Submission** `POST /contact`:
  - **Valid:** saves a `Lead` with `source: "website"`, `stage: "new"`,
    `consent_given_at` (now), `consent_version`, `submitted_ip` and
    `submitted_user_agent`, then redirects to `GET /contact/thanks`.
  - **Invalid:** re-renders the form with status 422. The visitor's answers are
    kept, the error summary lists every problem, and each field is linked to
    its error (existing form builder behaviour).
  - **Thank-you page:** the heading "Thanks, your enquiry is in." and the line
    "We read every enquiry and will reply by email." It must not promise an
    acknowledgement email; that arrives in 16b. A link returns to the home page.
- **Spam protection** (ADR-021). No CAPTCHA and no external service.
  - **Honeypot:** a top-level `website` text field. It sits inside an off-screen
    wrapper with `aria-hidden="true"`, and the input has `tabindex="-1"` and
    `autocomplete="off"`. A non-blank value discards the submission silently:
    nothing is saved, the response redirects to the thank-you page, and one log
    line without personal data records the discard.
  - **Timing token:** a top-level hidden field `form_token` holds the form's
    render time, signed by `Rails.application.message_verifier("enquiry_form")`.
    A missing or tampered token is discarded silently, like the honeypot.
  - **Too fast:** a valid token less than 3 seconds old re-renders the form
    (422). It keeps the answers, shows the base error "Please take a moment to
    check your details, then send again.", and issues a fresh token.
  - **After a validation error:** the 422 form keeps the submitted token,
    which already passed the timing check, so a visitor who corrects a field
    and sends again within 3 seconds is not told to slow down (F-34).
  - **Rate limit:** `rate_limit to: 10, within: 1.hour, only: :create`, counted
    per IP (the Rails default). Going over re-renders the form with status 429.
    It keeps the answers and shows the base error "You've sent several
    enquiries in a short time. Please try again later." When a contact email is
    set, the error ends with " or email <address>".
  - **Server-side validation** of every field, including that `service_choice`
    is a published service or `not_sure`.
- **Links to the contact page:**
  - "Start a project" in the header bar, the mobile drawer, the home hero and
    the home closing section now goes to `/contact`. It always shows; it no
    longer depends on a contact email being set.
  - The header "Contact" link moves from `/#contact` to `/contact`, through a
    data migration for existing databases and `db/content/populate.rb` for new
    ones.
- **Sitemap:** `/contact` is listed right after `/`. The thank-you page is not
  listed.
- **Admin enquiry list:**
  - `GET /admin/enquiries` lists website leads, newest first. Columns: received
    (date and time in the app time zone), name (links to the detail), company,
    service, country name. With no enquiries, an empty state reads "No
    enquiries yet".
  - `GET /admin/enquiries/:id` shows every submitted field, plus the received
    time, consent time and version, IP address and user agent. The email is a
    `mailto:` link. The description keeps its line breaks and is rendered as
    escaped plain text.
  - Read-only: there is no edit or delete.
  - Allowed for administrators and for staff with `can_manage_leads`
    (`docs/authorization.md` §3.1, Leads: list/show). Other staff get 403, and
    the sidebar shows "Enquiries" only to people allowed in.
- **Accessibility helper:** `axe-core-rspec` in the test group, plus one helper
  that checks against WCAG 2.0, 2.1 and 2.2 A and AA. A system spec covers the
  enquiry journey (P2-20).
- **Docs:** record the owner decisions and update the README.
- **Owner changes (2026-12-07, requested after steps 1 to 6 were verified):**
  - **Contact page:** the side column, beside the form from 60rem and under it
    on smaller screens, holds "What happens next" (three numbered steps that
    reuse the home page's How we work wording and promise no response time)
    and the "Prefer email?" card (only with a contact email). It stays in view
    while the form scrolls. Less space under the hero. A line beside "Send
    enquiry" reads "We'll reply to the email address above."
  - **Footer:** one row on ink: the copyright line, then "Terms of service",
    "Privacy" and "Cookies", always shown. The logo, tagline, the Services,
    Explore, Contact and Follow columns, and Sign in/Sign out leave the footer.
    Phone, address and social links still feed the JSON-LD.
  - **Legal pages:** a third system page, `cookies` ("Cookie Policy"), joins
    privacy and terms; the terms page is renamed "Terms of Service". `/privacy`,
    `/terms` and `/cookies` always answer. A published page shows its content.
    An unpublished one (or a missing row) shows its title and "This page is
    being written.", plus the contact email when set, with
    `<meta name="robots" content="noindex">`, and stays out of the sitemap.
    The legal wording is still the owner's to supply (OD-12). The consent
    checkbox's "privacy policy" link still appears only once the privacy page
    is published.
  - **Sign in and out:** with the footer legal-only, the header bar offers
    Sign in (signed out) or Sign out (signed in), and so does the end of the
    mobile drawer, which had no sign in before.
  - **Searchable country:** the country stays a select, and the
    `searchable-select` Stimulus controller turns it into a button that opens
    a list with a search box at its top. Typing filters the 249 names
    (ignoring case and accents, matches at the start of a word first); Up,
    Down and Enter pick, Escape closes. The hidden select still submits the
    ISO code, and without JavaScript the plain select works. A code that is
    not on the list is refused with "must be chosen from the list".

## Out of scope

- All email: Resend, `email_deliveries`, `EnquiryMailer`, the acknowledgement
  and admin notification, and the email delivery log. All of this is 16b.
- A budget field. It was removed from the form by owner decision on 2026-12-07,
  and the `budget_range` column is not created. Feature 18's staff estimate
  (`budget_cents`) is unaffected.
- A `phone` column. The form has no phone field, so the column is added by the
  first feature that writes one.
- Editing, assigning, archiving, deleting or converting leads; the pipeline;
  lead search, filters and pagination (features 18-23). Staff seeing leads
  assigned to them arrives with assignment in feature 19.
- The dashboard's "New enquiries" count (feature 23).
- "Book a call" and the home "Not sure what you need?" card stay email links.
- A CAPTCHA (ADR-021: only if real spam gets through, with approval).
- Retention or deletion rules for enquiry data (OD-12, A-12).
- Proxy and trusted-IP setup for `request.remote_ip` in production (feature 46).

## Build loop

- `workflow.stepReview: feature`: build every step in order without stopping,
  then present one review packet. `workflow.checkpointCommits: disabled`: no
  step commits. `/complete` makes the feature commit.
- After each step, run that step's focused specs. Run the full Verify (`bin/ci`)
  once after step 6.
- This feature handles untrusted public input, personal data and an
  authorization boundary, so `qualityGates.regular.independentReview:
  when-sensitive` selects an independent review before `/complete`.
- Stop and revise the spec if a step needs a product decision this spec does
  not make.

## Build steps

- [x] 1. **Leads table, Lead model and country list.**
  - A migration creates `leads` (see Data / contracts) with its check
    constraints, the foreign key to `services`, and indexes.
  - `Lead` model: enums, normalisation, the website-enquiry validations, and the
    `service_choice` mapping.
  - `Country` holds the ISO 3166-1 list.
  - A `:lead` factory.
  - Done when `bundle exec rspec spec/models/lead_spec.rb spec/models/country_spec.rb`
    passes, covering:
    - a valid website enquiry
    - each required field and length limit
    - an unknown, unpublished or `not_sure` service choice
    - consent required for website leads
    - the database checks rejecting a bad country, stage, source, timeline,
      and a website lead without consent
    - deleting a service sets `service_id` to null and keeps `service_label`

    `db/schema.rb` must also match the migration.
- [x] 2. **Contact page and submission.**
  - Routes, `Public::EnquiriesController` (`new`, `create`, `thanks`), and the
    form and thank-you views.
  - Honeypot, timing token, too-fast check and rate limit.
  - The parameter filter gains `contact_name` and `description`.
  - Done when `bundle exec rspec spec/requests/public/enquiries_spec.rb` passes,
    covering:
    - `GET /contact` 200, with every field and the timing token
    - a valid POST saving a lead with all metadata and redirecting to the
      thank-you page
    - an invalid POST 422 with the answers kept and no lead saved
    - consent missing
    - honeypot filled, and token missing or tampered: redirect, no lead
    - too fast: 422, no lead
    - the 11th POST in an hour: 429 with the rate-limit message (stub the
      counter as `spec/requests/sessions_spec.rb` does)
    - `GET /contact/thanks` 200
- [x] 3. **Links and sitemap.**
  - The header, drawer and home "Start a project" links go to `contact_path`.
  - A data migration moves published or draft header links whose URL is
    exactly `/#contact` to `/contact`, leaving everything else alone.
    `populate.rb` uses `/contact`.
  - The sitemap lists `contact_url`.
  - The `contact_mail_to` comment no longer claims there is no contact page.
  - Done when the migration spec, `spec/requests/public/sitemap_spec.rb`, and
    the existing layout, home page and navigation specs (updated to expect
    `/contact`) pass.
- [x] 4. **Admin enquiry list and detail.**
  - Routes and `Admin::LeadPolicy`: `index?` and `show?` are
    `user.staff_can?(:manage_leads)`. Its scope is all leads for those users
    and none otherwise.
  - `Admin::EnquiriesController` (`index`, `show`). It authorizes before any
    lookup, then loads records through `policy_scope`, website leads only.
  - Views, and the sidebar item.
  - A `can_manage_leads` staff member in `SpecWorld`.
  - Done when `bundle exec rspec spec/policies/admin/lead_policy_spec.rb spec/requests/admin/enquiries_spec.rb spec/requests/security/route_walk_spec.rb`
    passes, covering:
    - an admin and flagged staff see the list and the detail
    - unflagged staff get 403 and see no sidebar item
    - a non-website lead's detail is not found
    - the empty state
    - HTML in a description is shown escaped
- [x] 5. **Accessibility helper and enquiry journey.**
  - Add `axe-core-rspec` to the `:test` group and a support helper that checks
    against the WCAG 2.0, 2.1 and 2.2 A and AA tags.
  - `spec/system/enquiry_spec.rb`:
    - visit `/`, run axe, and follow "Start a project" to `/contact`
    - run axe, then submit empty: the error summary is shown, and axe runs on
      the error state
    - fill every field, `travel` 5 seconds, submit, and see the thank-you page
      (axe again); the lead exists
  - Fix any axe violation on these pages when it is a small markup fix.
    Otherwise stop and report it.
  - Done when `bundle exec rspec spec/system/enquiry_spec.rb` passes, and
    `bin/bundler-audit` stays clean.
- [x] 6. **Docs and final verification.**
  - `docs/decisions.md`: record the owner decision of 2026-12-07 (no budget on
    the enquiry form), the thank-you page, the silent spam discard, and phone
    deferred.
  - `docs/database-schema.md` leads: drop `budget_range`, mark `phone` as added
    by its first writer, and add `service_label` semantics ("Not sure yet").
  - `docs/PRD.md` §4.5: annotate the removed budget field.
  - `docs/testing-strategy.md`: axe runs on home and contact.
  - `README.md`: "Start a project" opens the contact form, and the Stage 2 row
    is updated.
  - Done when the docs match the built behaviour and `bin/ci` passes.
- [x] 7. **Owner changes: contact page, footer and legal pages.**
  - The contact page's side column, sticky from 60rem, and the reply line
    beside the button.
  - The one-row footer with the three legal links; `public_footer_services`
    and the unused footer styles are removed.
  - `Page::SYSTEM_PAGES` gains `cookies`, and terms becomes "Terms of Service".
    A data migration adds the draft Cookie Policy row and renames a terms row
    still titled "Terms and Conditions"; rolling back reverses both, keeping a
    cookies page that was published or given sections.
  - Sign in or out in the header bar and the mobile drawer.
  - The searchable country select (`searchable_select_controller.js` and its
    styles).
  - The route constraint accepts `cookies`. `Public::PagesController#show`
    renders the "being written" notice (200, `noindex`) for an unpublished or
    missing legal page.
  - Docs: `docs/decisions.md` (the owner decisions), `docs/design-system.md`
    (footer), `docs/database-schema.md` (system pages), `README.md`.
  - Done when the migration spec, `spec/requests/public_layout_spec.rb`,
    `spec/requests/public/pages_spec.rb`, `spec/requests/public/sitemap_spec.rb`,
    `spec/requests/public/enquiries_spec.rb`, `spec/models/{country,lead}_spec.rb`,
    `spec/system/enquiry_spec.rb` and `spec/system/authentication_spec.rb` pass
    (axe still clean on the reworked contact page), and `bin/ci` passes.
- [x] 8. **F-34: keep the timing token after a validation error.**
  - `Public::EnquiriesController#create` re-renders a failed save with the
    submitted token, which already verified and passed the 3-second check;
    `form_token` returns it when set and a fresh one otherwise.
  - `docs/decisions.md` ADR-021: say what the re-rendered form carries.
  - Done when `spec/requests/public/enquiries_spec.rb` shows the 422 form
    carrying the submitted token, and a corrected send 2 seconds later stores
    the lead; F-34 is marked `fixed`; and `bin/ci` passes.

## Files / areas

- `db/migrate/*_create_leads.rb`, `db/migrate/*_point_header_contact_link_to_contact_page.rb`, `db/schema.rb`
- `app/models/lead.rb`, `app/models/country.rb`
- `app/controllers/public/enquiries_controller.rb`, `app/views/public/enquiries/{new,thanks}.html.erb`
- `config/routes.rb`, `config/initializers/filter_parameter_logging.rb`
- `app/views/layouts/public.html.erb`, `app/views/public/pages/home.html.erb`, `app/helpers/application_helper.rb`
- `app/controllers/public/sitemaps_controller.rb`, `db/content/populate.rb`
- `app/policies/admin/lead_policy.rb`, `app/controllers/admin/enquiries_controller.rb`, `app/views/admin/enquiries/{index,show}.html.erb`, `app/views/layouts/admin.html.erb`
- `Gemfile`, `Gemfile.lock` (`axe-core-rspec`, test group)
- Specs:
  - `spec/models/{lead,country}_spec.rb`, `spec/factories/leads.rb`
  - `spec/requests/public/enquiries_spec.rb`, `spec/requests/public/sitemap_spec.rb`
  - `spec/requests/admin/enquiries_spec.rb`, `spec/policies/admin/lead_policy_spec.rb`
  - `spec/migrations/point_header_contact_link_to_contact_page_spec.rb`
  - `spec/support/{world,axe}.rb`, `spec/system/enquiry_spec.rb`
  - existing layout, home page and navigation specs that assert the old `mailto:` links
- `docs/decisions.md`, `docs/database-schema.md`, `docs/PRD.md`, `docs/testing-strategy.md`, `README.md`
- Step 7: `app/views/public/enquiries/new.html.erb`, `app/assets/tailwind/public-site.css`,
  `app/views/layouts/public.html.erb`, `app/helpers/application_helper.rb`, `app/models/page.rb`,
  `config/routes.rb`, `app/controllers/public/pages_controller.rb`, `app/views/public/pages/draft.html.erb`,
  `db/migrate/*_add_cookie_policy_page.rb`, `spec/migrations/add_cookie_policy_page_spec.rb`,
  `app/javascript/controllers/searchable_select_controller.js`, `app/assets/tailwind/application.css`,
  `app/views/components/_error_summary.html.erb`, `docs/design-system.md`

## Data / contracts

**`leads` table** (UUID primary key, timestamps):

| Column | Type | Rules |
|---|---|---|
| contact_name | string, not null | |
| email | string, not null | normalised to stripped lower case |
| company_name | string | stripped, blank becomes null |
| country | string, not null | check `country ~ '^[A-Z]{2}$'`; model requires a code in `Country` |
| service_id | uuid | FK -> services, `ON DELETE SET NULL`, indexed |
| service_label | string | the service's name at submission, or "Not sure yet" |
| timeline | string | check `IN ('asap','1_3_months','3_6_months','flexible')` or null |
| description | text, not null | stripped |
| source | string, not null | check `IN ('website','referral','email','phone','social','other')` |
| stage | string, not null, default `'new'` | check `IN ('new','contacted','qualified','proposal_sent','negotiation','won','lost')` |
| consent_given_at | timestamptz | |
| consent_version | string | |
| submitted_ip | inet | |
| submitted_user_agent | string | truncated to 1,000 characters |

- **Database check:** `source <> 'website' OR (consent_given_at IS NOT NULL AND
  consent_version IS NOT NULL)`.
- **Indexes:** `lower(email)` and `created_at`.

**Lead model**
- **Enums:** `stage`, `source` and `timeline` are string enums with
  `validate: true` (ADR-008). `timeline` also uses `allow_nil`. All three use
  `prefix: true`:
  - Unprefixed, `stage` would define a `Lead.new` scope.
  - Unprefixed, `source` would define `email?`, which clashes with the
    attribute's `email?`.
- **Website leads** (`source_website?`) additionally require:
  - `timeline` and `service_choice`
  - accepted `consent`
  - `consent_version == Lead::CONSENT_VERSION` (`"2026-12-07"`)
- **Virtual attributes:** `service_choice` (a published service id or
  `"not_sure"`) and `consent` (boolean).
  - A published service id sets `service_id` and `service_label` to that
    service.
  - `"not_sure"` sets `service_id` to nil and `service_label` to
    "Not sure yet".
  - Anything else is the error "Choose a service from the list".
- **Labels:** `Lead::TIMELINE_LABELS` maps each timeline value to its form
  label.

**Country:** `Country::NAMES` is a frozen hash of the 249 officially assigned
ISO 3166-1 alpha-2 codes to their common English short names ("New Zealand",
"United Kingdom", "United States"). It has `Country.name_for(code)`,
and `Country.options` sorted by name. No new gem.

**Routes**, inside the existing `scope module: :public, format: false`:
- `get "contact" => "enquiries#new", as: :contact`
- `post "contact" => "enquiries#create"`
- `get "contact/thanks" => "enquiries#thanks", as: :contact_thanks`

Admin routes: `resources :enquiries, only: %i[ index show ]`.

**Parameters:** `params.expect(lead: [ :contact_name, :email, :company_name,
:country, :service_choice, :timeline, :description, :consent ])`. The top-level
`website` (honeypot) and `form_token` are read separately. `source`, the
consent timestamp, the IP and the user agent are set by the server, never taken
from params.

**Timing token:**
- Value: `message_verifier("enquiry_form").generate(Time.current.to_i)`.
- `verified` returning nil is a discard. An age under 3 seconds is too fast.
- The form shown again after a validation error carries the submitted token
  back unchanged; the too-fast and rate-limit forms get a fresh one.
- There is no upper age limit, so a tab left open still works.

**Authorization:**
- `Admin::LeadPolicy` with `[:admin, Lead]` and the scope described in step 4.
  `Admin::BaseController` already refuses non-staff.
- Feature 19 will widen the scope to staff's assigned leads without changing
  these URLs.

## Testing

- **Model:** Lead validations, the service mapping, and the database checks.
  Country list integrity: 249 codes, all `/\A[A-Z]{2}\z/`, unique names, and
  NZ, AU, US and GB present.
- **Request:**
  - The public enquiry contract from step 2.
  - The sitemap includes `/contact`.
  - The admin list and detail, with the access matrix from step 4.
  - The route walk covers the new admin routes automatically.
- **Policy:** `Admin::LeadPolicy` for admin, flagged staff, unflagged staff and
  a client user.
- **Migration:** the header link moves only when its URL is exactly
  `/#contact`.
- **System:** the enquiry journey with axe checks, and updated layout and
  navigation specs.
- **Gate:** `bin/ci`, which runs RuboCop, the gem and importmap audits,
  Brakeman, the CSS build and all RSpec.
- **Baseline:** GitHub Actions run 47717440688 passed all four jobs on `main`
  at `d404bd3`, the base of this branch. No local Verify was rerun while
  writing this spec.

## Notes for the AI

- **Git:** use `export PATH="/Library/Developer/CommandLineTools/usr/bin:$PATH"`,
  because `/usr/bin/git` is blocked. Never add AI attribution to commits
  (AGENTS.md).
- **Rate limit in tests:** the test cache is `:null_store`, so stub
  `Public::EnquiriesController.cache_store.increment` with a `MemoryStore`
  counter, as the sessions, account and MFA specs do.
- **Timing check:** request specs use `travel`. The system spec renders the
  form, then calls `travel 5.seconds` before submitting. The Capybara server
  runs in the same process, so the stub applies to it.
- **axe:** confirm the `axe-core-rspec` 4.14 matcher API (`be_axe_clean`,
  `according_to`) from the installed gem's README. Context7 has no entry for
  the Ruby gems. Run the checks against the real page, not a fragment.
- **Country names:** if you need a source for the codes, macOS
  `/usr/share/zoneinfo/iso3166.tab` lists all 249. Its names follow tz
  conventions ("Britain (UK)"), so write the common English names instead.
- **Silent discards:** never render anything that tells a bot why it was
  discarded. Log only the reason ("honeypot" or "token"), never the submitted
  values.
- **Rendering:** render all user-supplied text with normal ERB escaping. In the
  detail view, use `whitespace-pre-line` for the description, not
  `simple_format` or `html_safe`.
- **Turbo:** keep 422 and 429 responses rendering the form, so the error
  summary takes focus.
- **Services:** with none published, the service select offers only "Not sure
  yet". Don't add a fallback list.
- **Interim state:** with 16a alone, nobody is emailed about a new enquiry.
  That's acceptable because nothing is deployed yet (host OD-01 is open). 16b
  follows.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":25215,"specSha256":"d07bc210900c64c8d4f2238f250f940ed884575e971ab9e85f9e7f5755b411f4","branch":"refs/heads/feature/contact-page-enquiry-form-and-enquiry-list","head":"adc8bf22e00fb415b8bdd0a062aa296d5c4b98a1","baseRef":"refs/heads/main","baseCommit":"d404bd34b5f62e529087dbe57b4cd24c277e5bd7","sourceTree":"bd78f8739f7a9164ed2ec6b2e7b3ebc3db338c69","landing":"local-merge","absentOptional":[]} -->

## Findings

### 16a/F-34 [P3] closed - A visitor who corrects a form error within 3 seconds is told to slow down

**File:** app/controllers/public/enquiries_controller.rb:64 (also app/controllers/public/enquiries_controller.rb:48, app/views/public/enquiries/new.html.erb:19)
**Found:** 2026-12-07 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** Every render of the form, including the 422 re-render after a validation error, puts a fresh render time in `form_token`. The too-fast check then measures from that re-render, not from when the visitor first opened the form. A scratch request probe (run from outside the repo, then deleted) sent an enquiry with consent unticked and got 422 "Consent is needed so we can reply". Sending the corrected form 2 seconds later with the re-rendered token also got 422, now showing only "Please take a moment to check your details, then send again.", and no lead was stored. Ticking one checkbox and pressing "Send enquiry" can easily take under 3 seconds, so a real visitor on the main enquiry path can get a second, confusing error. The answers are kept and a later send succeeds, so the visitor can recover. The spec's token contract ("the form's render time") matches the code, so this is a gap in the design rather than a broken contract. No spec covers a quick resend after a validation error.
**Suggested fix:** When `create` re-renders after a failed validation, reuse the submitted token that already verified (for example, set `@form_token` from `params[:form_token]` and have the `form_token` helper return it when present). That token already passed the 3-second check, so it still proves the visitor spent time on the form. Keep the fresh token for the too-fast re-render, as the spec requires. Add a request example: an invalid send, then a corrected send 2 seconds later with the re-rendered token, stores the lead. No current requirement is lost.
**Resolution:** Fixed in feature 16a step 8. A failed save in `Public::EnquiriesController#create` now re-renders the form with the submitted token, which already verified and passed the 3-second check (`@form_token = params[:form_token]`; `form_token` returns it when set). The too-fast and rate-limit forms still get a fresh token. Covered by the new example in `spec/requests/public/enquiries_spec.rb` ("keeps the token when the form comes back with a mistake, so a quick correction goes through"): the 422 form carries the same token, and the corrected send 2 seconds later stores the lead. The example fails without the fix. Re-reviewed 2026-12-07 by /audit independent (target adc8bf2): closed. `create` (`app/controllers/public/enquiries_controller.rb:34-38`) reaches the failed-save branch only after `form_started_at` verified `params[:form_token]` as a signed Integer render time, so the value carried back is a genuine token, never arbitrary input, and `hidden_field_tag` escapes it. The too-fast branch and the 429 form still issue a fresh token. Without the fix, the example's `eq(token)` assertion fails, because the re-rendered token would carry the later render time. The full suite passes with it. The repair adds no new weakness: a valid token could already be reused, because the spec sets no upper age.

## Independent review

**Status:** passed
**Target commit:** adc8bf22e00fb415b8bdd0a062aa296d5c4b98a1
**Base commit:** d404bd34b5f62e529087dbe57b4cd24c277e5bd7
**Base ref:** origin/main
**Spec hash:** d07bc210900c64c8d4f2238f250f940ed884575e971ab9e85f9e7f5755b411f4
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-07T00:59:17Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-07T01:06:45Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `d404bd34b5f62e529087dbe57b4cd24c277e5bd7..adc8bf22e00fb415b8bdd0a062aa296d5c4b98a1` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `git rev-parse HEAD`, `git merge-base origin/main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`: pass (HEAD, merge base and spec hash match the request; the spec is tracked, so there is no snapshot; only `blueprint/context/findings.md` and `blueprint/context/review.md` differ), checked before review and again before writing
- `bin/rubocop`: pass (233 files inspected, no offenses detected)
- `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`: pass (0 security warnings, 0 errors)
- `bin/bundler-audit`: pass (no vulnerabilities found, local advisory database, no update)
- `bin/rails db:test:prepare`: pass
- `bin/rails tailwindcss:build`: pass
- `bundle exec rspec`: pass (749 examples, 0 failures, 0 pending; includes the headless Chrome system specs `spec/system/enquiry_spec.rb` and `spec/system/authentication_spec.rb`); `git status` afterwards unchanged
- `RAILS_ENV=test bin/rails runner` (read-only, nothing saved): pass (a 21-line description of 4,997 characters with LF breaks is 5,017 characters with CRLF breaks and fails the 5,000 limit)
- Scratch system probe outside the repo (`/private/tmp/claude-501/s/431185479947/scratchpad/probe/crlf_probe_spec.rb`, deleted afterwards): pass (with Turbo the same 4,997-character description is sent with LF breaks and is stored, so the normal path is not affected)
- `bin/importmap audit`: unavailable (not run: it queries the npm registry, a network-backed audit)
- `bin/ci`: unavailable (not run as one command: its `bin/setup` step runs `db:prepare` on the development database, which could rewrite the tracked `db/schema.rb`; every other step was run individually above)

## Evidence

- Reviewed the full `d404bd3..adc8bf2` delta (60 files, 2 commits) against the verified spec: `Public::EnquiriesController`, `Lead`, `Country`, the three migrations and `db/schema.rb`, `Admin::EnquiriesController`, `Admin::LeadPolicy`, the enquiry, thank-you, draft, admin list and detail views, the public and admin layouts, `Public::PagesController`, `Public::SitemapsController`, `ApplicationHelper`, routes, `filter_parameter_logging.rb`, `en.yml`, `searchable_select_controller.js`, both CSS files, `populate.rb`, the Gemfile and lockfile, the docs and README, and every new or changed spec. Context read: `Admin::BaseController`, `Public::BaseController`, `ApplicationPolicy`, `User#staff_can?`, `Publishable`, `Page.ensure_system_pages!`, the SEO tags partial and the page hero partial.
- Trust boundary (public form): `params.expect(lead: FIELDS)` excludes `source`, `stage`, the consent record, the IP and the user agent. The server sets them, and a spec posts all four and finds them ignored. The honeypot and the token are read separately. A missing, forged, other-purpose, non-Integer or array token is discarded with a fixed log line and no values (spec covers 7 variants). `service_choice` resolves only through `Service.published.find_by`, so a draft or malformed id is refused without an exception. Country, timeline, stage and source are checked by both the model and the database.
- Rate limit: `rate_limit to: 10, within: 1.hour, only: :create` runs before the discard, so discarded posts count too. The 429 form keeps the answers and issues a fresh token, and both message variants are spec covered with a real counter store.
- Authorization: `Admin::BaseController#require_staff` runs, then `authorize [ :admin, Lead ]` runs before any lookup, then loading goes through `policy_scope` and `source_website.find`. Unflagged staff get 403 even for a missing id, non-website leads give 404, and edit, update and delete routes do not exist (all spec covered). The policy covers admin, flagged, unflagged, deactivated and client users. The sidebar item is shown only when `policy([ :admin, Lead ]).index?` allows it.
- Output escaping: every user-supplied value goes through `<%= %>`, with no `html_safe`, `raw` or `simple_format`. The description uses `whitespace-pre-line`. `mail_to` takes only addresses that match the anchored `URI::MailTo::EMAIL_REGEXP`. The searchable select builds its options with `textContent`. An escaping spec covers the list and the detail.
- Personal data in logs: `contact_name` and `description` were added to `filter_parameters`, and `email` and `form_token` were already filtered by the partial matches `:email` and `:token`.
- Performance: the admin list reads only `Lead` columns, with no association, so there is no N+1. `offered_services`, `public_legal_pages` and `Country.options` are memoized. The `created_at` and `lower(email)` indexes exist.
- F-34 repair re-examined at the target, with no new defect found. Details are in the ledger.
- Tests lens: no skipped, focused, pending or placeholder examples were found in the delta. The F-34 example would fail without the fix. The migration specs cover the up and down paths and the keep-alone cases.
- The ledger entries F-18 to F-33 cover code outside this delta and were not re-examined.

## Findings

- F-34 [P3] closed: a quick correction after a validation error is no longer refused as too fast
- F-35 [P3] open: the stale sitemap comment and the legal-pages helper that fetches rows nobody reads (re-examined, unchanged)
- F-18 [P2] and F-19, F-20, F-21, F-22, F-23, F-25, F-26, F-31, F-32, F-33 [P3] carried forward from earlier features, unchanged
- No new findings

## Remaining risk

- `bin/importmap audit` was not run (it needs the network), so the importmap pins were not checked against current advisories in this review.
- `bin/ci` was not run as one command. Its steps were run one by one, except `bin/setup` (`db:prepare` on the development database) and the importmap audit.
- The admin enquiry list is unbounded and has no pagination. The spec defers this to features 18 to 23.
- The rate limit counts by `request.remote_ip`. Until proxy and trusted-IP setup (feature 46, out of scope), production may count every visitor under a proxy address, or a client may change its key with a forged `X-Forwarded-For`. Neither was verified here.
- A no-JavaScript submission sends textarea line breaks as CRLF (per the HTML standard), so a description just under the browser's 5,000-character `maxlength` with many line breaks can fail the server's 5,000 limit. The visitor gets a 422 with their answers kept. Not reproduced in a browser without JavaScript.
- `/check` was not run (not required). The searchable select's Turbo-cache restore path (`connect` calls `teardown`) has no automated spec.

## Try it now

Run or do:

Run `bin/dev`, then open http://localhost:3000/contact. Fill in every field: choose the country by clicking **Choose a country**, typing `zeal` and picking **New Zealand**. Leave the consent box unticked. Wait a few seconds, then press **Send enquiry**. Then tick the consent box and press **Send enquiry** again straight away.

Expected:

The first send returns the form with your answers kept and "Consent is needed so we can reply" in the error box. The second, immediate send goes to `/contact/thanks` with the heading "Thanks, your enquiry is in.", and does not show "Please take a moment…".

This proves:

A visitor can find a country by searching, fix a mistake and send again at once, and the enquiry reaches the thank-you page.
