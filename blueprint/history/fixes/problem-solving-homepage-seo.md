# Fix: Problem-solving homepage SEO

**Type:** Fix
**Status:** verified
**Branch:** fix/problem-solving-homepage-seo

## The problem

The homepage reads as a generic agency pitch ("Digital products that drive
real business growth.") and its search snippet says little about the problems
visitors search for. Search engines get only a title and meta description: no
canonical URL, no social preview tags and no structured data. The FAQ section
kind exists but is always hidden because FAQs are not built yet, so there is no
place to answer the questions people actually search.

## The fix

Make the homepage answer the problems New Zealand businesses search for, and
give search engines and social previews accurate, structured information.
Requested 2026-12-02. This pulls forward the FAQ half of build-plan feature 14
(P2-11) and the meta-tag part of feature 15; it does not check those items off.
Testimonials, sitemap and image variants stay in their planned features.

Content rules (project overview, "Content honesty"): no invented metrics,
client names, results, timelines or prices. Plain New Zealand English.

**1. Problem-led homepage copy.** Proposed direction, refined during build:

| Where | Now | Proposed |
|---|---|---|
| SEO title | Nodeva Digital \| Websites & Custom Software | Web Design & Custom Software in New Zealand \| Nodeva Digital |
| Meta description | Generic services sentence | Losing enquiries, re-typing jobs or chasing client updates? Nodeva Digital builds websites, custom software and client portals that fix it for NZ businesses. |
| Hero heading (h1) | Digital products that drive real business growth. | Fix the website and admin problems holding your business back. |
| Hero subheading | Generic | Names the outcomes: enquiries answered, jobs entered once, clients able to see progress, for businesses in New Zealand and beyond. |
| Intro | "Built around your business, not a template." | "The problems we help businesses solve": a website that gets visits but few enquiries, admin re-typed across spreadsheets and tools, clients chasing updates by email, systems that do not talk to each other. |
| Services, process, CTA | Generic headings | Problem-to-solution headings, for example "Tell us what is slowing your business down." |

The demo's example data already shows these problems and stays as it is.

**2. FAQs (P2-11).** A `faqs` table exactly as planned in
`docs/database-schema.md` (question, rich-text answer, position, status),
managed in admin like services (list, add, edit, publish, reorder, delete,
content managers only) and shown by the existing FAQ section kind as an
accessible disclosure list. Only published FAQs show; the section stays hidden
when none are published. Proposed homepage questions:

- My website gets visitors but few enquiries. What can help?
- How do I stop re-typing the same job into several tools?
- Do I need custom software, or can my existing tools be connected?
- Can you improve my current website instead of rebuilding it?
- How do clients see project progress without emailing me?
- How much does a website or custom app cost? (answer: tailored quote after
  scoping, no figures)
- Do you work with businesses outside New Zealand?

**3. Technical SEO for public pages.**

- A canonical link for every public page (no query string).
- Open Graph and Twitter summary tags from the page's title and description,
  with site name, `en_NZ` locale and the existing 512px icon as the image.
- JSON-LD from saved settings only: `ProfessionalService` (name, URL, email,
  logo, area served New Zealand) and `WebSite` on the homepage, and `FAQPage`
  wherever the FAQ section shows published FAQs. Values are escaped for a
  script context.

**Applying the copy.** Update `db/content/populate.rb` for fresh installs (it
also creates the published FAQs), then apply the new homepage copy and FAQs to
the current development database once with a reviewed one-off runner command.
Production content is entered through Admin → Pages and Admin → FAQs.

Must not break: content-honesty rules, one `h1` per page, section publication
and hiding rules, the content script's development-only guard and edit
preservation, authorization for content managers, and existing public routes.

## Build steps

- [x] **1. FAQs.** Migration, model, admin screens (with sidebar link and
  audit/authorization matching services), public rendering in the FAQ section,
  and specs.
  **Done when:** a content manager can add, edit, publish, reorder and delete
  FAQs; other staff and clients cannot; the homepage FAQ section lists only
  published FAQs in order as expandable questions and hides when none are
  published; answers keep rich-text sanitization.

- [x] **2. Technical SEO tags.** Canonical, Open Graph, Twitter and JSON-LD
  output in the public layout, with specs.
  **Done when:** every public page has one canonical URL and social tags that
  match its title and description; the homepage has valid `ProfessionalService`
  and `WebSite` JSON-LD; a page showing published FAQs has `FAQPage` JSON-LD
  matching them; draft FAQs never appear; stored text containing `</script>`
  cannot break out of the JSON-LD block.

- [x] **3. Problem-led homepage copy.** Update the content script with the new
  homepage copy and published FAQs, apply them to the development database once,
  and keep the content population specs passing.
  **Done when:** a fresh development CMS shows the new title, description,
  headings, copy and FAQs; a second run adds nothing and preserves edits; the
  current development homepage shows the same after the one-off update; the copy
  contains no invented metrics, names, timelines or prices.
  **Evidence 2026-12-02:** `spec/models/faq_spec.rb`, `spec/requests/admin/faqs_spec.rb`
  (content managers manage and audit-publish FAQs; staff without the content
  permission get 403 and no sidebar link) and `spec/requests/public/pages_spec.rb`
  (published FAQs in order as disclosure rows, sanitized, section hidden without
  them). `spec/requests/public/seo_spec.rb` covers canonical URLs without query
  strings, matching social tags, agency and FAQ JSON-LD, and a stored
  `</script>` staying inside JSON. `spec/tasks/content_population_spec.rb`
  covers the new homepage copy, 7 published FAQs, reruns adding nothing and no
  currency, percentage or duration figures. The one-off runner applied the copy
  and 7 FAQs to the development homepage; the browser showed one `h1`, the new
  title and description, `ProfessionalService`, `WebSite` and `FAQPage` JSON-LD,
  keyboard-opened FAQs, a three-line hero on desktop and no overflow at 375px.
  The hero display size was reduced slightly so the longer headline fits.

- [x] **4. Repair review findings F-29 and F-30.** Requested after the first
  independent review. Public routes drop the optional format suffix, and a page
  shows only its first published FAQ section.
  **Done when:** `/about.html`, `/services.html` and service pages with `.html`
  return 404 while `/about` keeps its canonical URL; a page with two published
  FAQ sections renders the list and the `FAQPage` JSON-LD once.
  **Evidence 2026-12-02:** new `spec/requests/public/seo_spec.rb` examples cover
  both; public request specs pass (34 examples).

## Verify

1. Focused specs for FAQs (model, admin requests, public rendering), SEO tags
   and content population.
2. `bin/ci` (RuboCop, audits, Brakeman, full RSpec).
3. View source on `/`, `/about` and a service page: one canonical URL, matching
   social tags, and JSON-LD that parses. Check `/` in the browser on desktop and
   phone: the new hero, intro and FAQ list, with questions expandable by keyboard.
4. Optionally paste the homepage into a structured-data testing tool.

Regular gates: this adds a migration and admin authorization, so independent
review is selected (`when-sensitive`).


<!-- blueprint:completion {"schemaVersion":2,"specBytes":7886,"specSha256":"0e7fe6ddc586436898efcd350c4446f034db24c47463453928f0f4662904b8c5","branch":"refs/heads/fix/problem-solving-homepage-seo","head":"b7609dba11747770728e7dcd29ef20d913d0ee70","baseRef":"refs/heads/main","baseCommit":"68e33b77f6c2e16c5de8a10e47a5d1a8469fc8be","sourceTree":"eebcd7be9b6b12514f62867ef838ffe9665fb852","landing":"local-merge","absentOptional":[]} -->

## Findings

### problem-solving-homepage-seo/F-29 [P3] closed - A format-suffixed URL such as /about.html declares itself canonical

**File:** app/views/public/shared/_seo_tags.html.erb:6
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** The canonical URL is built from `request.path`, which drops the query string but keeps the optional `(.:format)` route segment. A read-only probe of the dev server showed that `/about.html` and `/services/business-websites.html` return 200 and give `<link rel="canonical" href=".../about.html">` instead of `/about`. A trailing slash is already normalised (`/about/` gives `/about`). The spec asks for "one canonical URL" per public page, but any `.html` variant that gets linked declares itself the original, which defeats the canonical tag. The impact is low because nothing on the site links to these variants.
**Suggested fix:** Build the canonical URL from the route without the format, for example `url_for(only_path: false, format: nil)` or `"#{request.base_url}#{request.path.delete_suffix(".#{request.format.symbol}")}"` when `params[:format]` is present. Add one `seo_spec` example for `/about.html`. No current requirement is lost.
**Resolution:** Fixed in step 4 of fix/problem-solving-homepage-seo: the public route scope sets `format: false`, so `/about.html`, `/services.html` and `/services/<slug>.html` return 404 and each page has one address and canonical URL. Closed 2026-12-02 by /audit independent (scope: current, b7609db): `config/routes.rb` scopes the public routes with `format: false`; a read-only probe of the dev server returned 404 for `/about.html`, `/services.html` and `/services/business-websites.html` and canonical `/about` for `/about` and `/about/`; no app code or spec relied on format-suffixed public URLs; the new `seo_spec` example passes.

### problem-solving-homepage-seo/F-30 [P3] closed - Two published FAQ sections on one page print the list and the FAQPage JSON-LD twice

**File:** app/views/public/pages/_section.html.erb:93
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** `PageSection` does not limit a page to one section per kind, and every `faqs` section renders all published FAQs and calls `content_for :structured_data, faq_page_json_ld(@faqs)`. A content manager who adds a second FAQ section, or copies one to another position, gets the same question list twice. The head also gets two identical `FAQPage` blocks, and Google's structured-data guidelines allow only one per page. This is reachable only through admin content choices and does no harm beyond duplicated markup.
**Suggested fix:** Emit the FAQPage JSON-LD once per page, for example only when `!content_for?(:faq_structured_data)`, or from `_page.html.erb` when any shown section is `faqs`. Optionally, render the list only for the first FAQ section. Add a request example with two published FAQ sections that expects one `FAQPage` block. No current requirement is lost.
**Resolution:** Fixed in step 4 of fix/problem-solving-homepage-seo: the pages controller keeps only the first published FAQ section, so the list and the `FAQPage` JSON-LD render once. Closed 2026-12-02 by /audit independent (scope: current, b7609db): `Public::PagesController#load_sections` keeps only `faqs_section` (the first published FAQ section), the section partial is the only `faq_page_json_ld` caller, and the two-section `seo_spec` example passes with one list and one `FAQPage` block.

## Independent review

**Status:** passed
**Target commit:** b7609dba11747770728e7dcd29ef20d913d0ee70
**Base commit:** 68e33b77f6c2e16c5de8a10e47a5d1a8469fc8be
**Base ref:** main
**Spec hash:** 0e7fe6ddc586436898efcd350c4446f034db24c47463453928f0f4662904b8c5
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-02T00:34:53Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-02T00:38:25Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

### Handoff

Review the active spec and the complete `68e33b7..b7609db` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

### Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`: pass (HEAD = target, merge base = base, spec hash matches, only `blueprint/context/review.md` differed; spec is tracked, no snapshot)
- `git diff 68e33b7..b7609db` (32 files, 2 commits): reviewed in full
- `bin/rubocop`: pass (242 files, no offenses)
- `bin/brakeman --no-pager -q`: pass (0 warnings)
- `bin/bundler-audit`: pass (no vulnerabilities)
- `bin/importmap audit`: pass (no vulnerable packages)
- `bundle exec rspec`: pass (890 examples, 0 failures, including the route-walk authorization sweep)
- Read-only `curl` GETs against the dev server on port 3002 (`/`, `/about`, `/about/`, `/about.html`, `/services`, `/services.html`, `/services/business-websites`, `/services/business-websites.html`, `/?utm=1`): pass

### Evidence

- Migration `20261202010000_create_faqs` is reversible and matches `docs/database-schema.md` `faqs` (question, position, status with check constraint; answer as Action Text); `(status, position)` index serves `Faq.published.ordered`.
- Admin FAQ controllers include `ManagesContent` (authorize `Admin::ContentPolicy` before any lookup, records loaded through `content_scope`), strong params allow only `question` and `answer`, publication goes through `PublishesContent` (locked, audited `content.published`/`content.unpublished`); sidebar link gated by the same policy; `spec/requests/admin/faqs_spec.rb` covers admin, content staff and refused staff; `Admin::BaseController#require_staff` blocks clients.
- Answers use `cms_rich_text` (no attachments or images) and render through Action Text's sanitizer; the public spec stores `onclick` and `<script>` directly and proves both are stripped.
- Meta and Open Graph values are escaped exactly once (content_for SafeBuffer; live output shows `&amp;`); JSON-LD uses `json_escape(to_json)` so `</script>` stays inside the block (spec proves it); the nonce matches the per-request CSP header nonce.
- Canonical and `og:url` use `request.base_url` plus the normalized path with no query string; production requires `APP_HOST` and restricts `config.hosts`, so the Host header cannot poison them; `/about/` canonicalizes to `/about`.
- `format: false` makes `.html` variants 404; no view, controller, helper, JavaScript or spec used format-suffixed public URLs; `/up` and non-public routes are outside the scope.
- Public pages add two bounded queries (published FAQs with eager-loaded answers); admin index does not load rich text; only the first published FAQ section renders.
- Published copy (homepage, 7 FAQs) contains no metrics, client names, results, timelines or prices; claims map to seeded services (websites, custom apps, portals, integrations, maintenance); the content spec guards against currency, percentage and duration figures; the dev-only guard and edit-preservation remain.
- Live homepage has one `h1`, parsable `ProfessionalService`/`WebSite` and `FAQPage` JSON-LD from saved settings and published FAQs only.
- Ledger: F-29 and F-30 repairs are in this delta and were re-verified, so both moved to `closed`. F-27 and F-28 repairs predate the base and were not re-reviewed.

### Findings

- F-31 [P3] open: the JSON-LD helper comment misstates how stored text is escaped (app/helpers/seo_helper.rb:3)
- F-29 [P3] closed, F-30 [P3] closed
- No P0 or P1 findings

### Remaining risk

- `bin/ci` was not run as a whole because its setup step prepares databases; its RuboCop, audit, Brakeman and RSpec steps were run individually and passed.
- No external structured-data testing tool was used; JSON-LD was validated by parsing only.
- Unverified: Turbo Drive head merging may leave a previous page's JSON-LD block in the live DOM after client-side navigation. Crawlers load pages fresh, so search output is unaffected.
- Dashboard activity (`blueprint/.state/run.json`) was not written because this reviewer was limited to the findings and review files.
- Open P2/P3 findings from earlier work (F-18 to F-28) are outside this delta and were not re-reviewed.

## Try it now

1. Open `/` and scroll to "Common questions about websites and custom software".
   Open a question with Tab then Enter.
2. Open `/about.html`: it returns 404, while `/about` works normally.
3. View the homepage source: one canonical link, matching `og:` and `twitter:`
   tags, and two JSON-LD blocks (business and site, plus FAQ).
4. In Admin → FAQs, add a draft question and confirm it stays off the site until
   it is published.
