# Fix: Homepage content and rendering

**Type:** Fix
**Status:** verified
**Branch:** fix/homepage-content-and-rendering

## The problem

The committed homepage still renders the Rails placeholder despite the existing
CMS pages, sections, navigation and services. The current branch already contains
uncommitted work connecting those records to the public site, supplying development
content, and adjusting presentation and navigation. That work has no active spec
or recorded verification against an agreed scope.

This spec captures that existing work for review. Its unchecked steps mean the
changes still need to be inspected and verified, not that implementation is absent.
Preserve the existing working-tree changes and reuse them during `/implement`.

## The fix

Use the existing Page, PageSection, Service, SiteSetting, MediaAsset and
NavigationLink contracts to render the homepage and its supporting destinations.
Keep the implementation in the existing Rails views, controller, helper, CSS and
Stimulus controller, without new dependencies or schema changes.

- Render published sections in position order. Support hero, intro, text,
  highlights, process steps, reasons, services and CTA sections. Hide empty
  collections and the unavailable portfolio, testimonial and FAQ sections.
- Serve published `/about`, `/process`, `/pricing`, `/contact`, `/privacy` and
  `/terms` pages through an explicit route allowlist. Missing or draft supporting
  pages return 404. A missing or draft homepage shows a safe agency-name fallback
  without exposing its sections.
- Use page SEO with site defaults, meaningful heading levels and existing rich
  text sanitization. Escape plain content, validate CTA URLs at render time, and
  preload section media, rich text and service images to avoid per-record queries.
- Share service cards between the homepage and `/services`. Retain the existing
  service detail routes and publication rules.
- Keep the current draft's theme-aware hero and footer, responsive service cards,
  desktop-only hero artwork, scroll reveals and short public-page transitions.
  Preserve keyboard access, theme persistence, reduced-motion behavior and usable
  navigation without view-transition support. Use the current artwork and design
  documents as the baseline; no new visual redesign is included.
- Fix the reported opposite-theme flash after toggling light/dark and clicking
  the logo. The saved preference must apply throughout Turbo previews, final
  renders and reloads, including cached pages from before the toggle. Keep the
  theme button's accessible label consistent with the displayed theme.
- Provide an explicit development-only content script with the existing agency
  copy, seven services, illustrative images and navigation. Preserve edited
  content, avoid duplicate records on reruns, and keep it outside `db:seed`.
  Contact uses the configured email; legal pages remain drafts pending approved
  text. Do not invent client work, testimonials, metrics or prices.

This is a bounded completion of the existing homepage work. It overlaps the page
assembly portion of feature 15 but does not mark that feature complete. Sitemap,
the remaining SEO/image-variant work, portfolio, testimonials, FAQs, enquiry
submission and email delivery remain in their planned features. Existing ledger
findings are outside this fix. No production content population is included.

## Build steps

- [x] **Theme-flash repair requested during spec review.** Reproduce logo
  navigation after switching to each theme; repair stale theme restoration in
  the existing toggle and Turbo render handler.
  **Done when:** clicking the logo on the homepage or returning from another page
  never applies the opposite theme during a cached preview or final render;
  reloads preserve the selection and the toggle label stays correct. Record
  browser regression evidence for both directions. This targeted repair does
  not mark the three broader review steps below complete.

- [x] **1. Review and finish published CMS rendering.** Inspect the existing
  controller, routes, helper and page partials; make only repairs needed for the
  rendering and publication contracts above. Review the request coverage.
  **Done when:** `/` renders published sections in order; draft content stays
  private; supporting routes return the intended page or 404; empty/unavailable
  sections disappear; SEO, sanitized body content and safe CTA links render;
  increasing sections and service images does not introduce per-record queries.

- [x] **2. Review and finish development content population.** Inspect
  `db/content/populate.rb`, its README and existing image assets. Verify the
  development guard, preservation of edited records and repeatability using
  disposable development data before touching an existing local content set.
  **Done when:** an empty development CMS gains the intended homepage, supporting
  pages, seven services and working navigation; a second run adds no duplicates
  and preserves edited copy, settings and links; non-development execution exits
  before writes; legal and unavailable content stays unpublished. Image alt text
  describes the illustrative artwork and contact details agree with settings.
  **Evidence 2026-12-02:** `spec/tasks/content_population_spec.rb` runs the
  script on the isolated test database (development stubbed): it refuses
  non-development execution before writing, populates an empty CMS once with
  unavailable content left unpublished, preserves edited pages, services,
  settings and links across reruns without duplicates, and leaves edited
  metadata alone. The script was not re-run against the local development
  database in this session. Tagline, footer text and footer links were later
  removed from the script with step 4.

- [x] **3. Review and finish public presentation and navigation.** Verify the
  shared service cards, theme-aware hero/footer, responsive layout, reveal
  lifecycle and Turbo transitions. Keep the design documentation consistent with
  the reviewed behavior and flag any remaining conflict with the planning docs.
  **Done when:** desktop and phone layouts are usable in both themes; the hero
  artwork appears only at desktop width; service details are accessible with
  keyboard focus and touch; CTAs reach the intended pages; content remains visible
  after Turbo back navigation; reduced motion avoids decorative animation; links
  still work without view-transition support; existing public navigation and
  service detail behavior pass their regression checks.
  **Evidence 2026-12-02:** superseded in part by step 4, which removed the
  light theme and replaced the hero artwork with the demo, so "both themes" and
  "artwork only at desktop width" no longer apply. The remaining criteria are
  covered by `spec/system/homepage_spec.rb` (keyboard focus and touch on service
  cards, CTA to contact, reveal state after Turbo back navigation, reduced
  motion), `spec/system/public_navigation_spec.rb` (short view transition,
  instant navigation with reduced motion, navigation without view-transition
  support) and `spec/system/services_spec.rb`, all passing in the final run.

- [x] **4. Landing layout redesign (requested 2026-12-02).** Rework the public
  layout and homepage sections to follow the reference layout of
  algotradinghub.io, keeping Nodeva's own logo, fonts, teal accent and CMS copy:
  floating pill header with a contact CTA, an always-dark hero with an oversized
  headline, split subheading/CTA row and an interactive demo with clearly
  labelled example data (tabs for enquiries, job admin and client updates,
  each switchable between "the problem" and "with Nodeva"; no real clients,
  results or metrics) in place of the hero artwork, alternating
  page/band sections with mono kickers, two-column section heads, image-led service cards with always-visible details (shared with `/services`, a lone last card laid out wide), process
  steps as a four-column grid, reasons and highlights as label/description
  rows, and an always-dark closing CTA that runs into a dark footer. Supporting
  pages and `/services` get a dark title band with breadcrumb and lede,
  connected process step cards, numbered rows and, on Contact, an email card;
  content sections alternate backgrounds by position. The footer becomes a slim
  bar with copyright, published legal pages only and sign in, plus contact and
  social columns when set. Tagline, footer text and footer navigation are
  removed from admin, and the `RetireFooterContent` migration drops those
  columns, deletes footer links and limits navigation links to the header.
  On phones the contact CTA moves into the menu and the demo tabs become a
  custom dropdown. The whole site becomes dark only (public
  first, then admin, then portal and sign-in, all requested the same day): the
  `nodeva-light` theme, theme toggle, `theme` cookie, `theme_name` helper,
  theme Stimulus controller and Turbo theme sync are removed, and every layout
  renders `nodeva-dark`. This replaces the
  earlier "no new visual redesign", "both themes" and "desktop-only hero
  artwork" limits for these surfaces only.
  **Done when:** the homepage reads as the reference layout on desktop and
  phone; the demo works by pointer and keyboard (arrow, Home and End keys on
  the tabs); every layout renders dark with no theme toggle; existing
  specs pass with expectations updated only where behaviour intentionally
  changed.
  **Evidence 2026-12-02:** final `bin/ci` passed on the landed tree: setup,
  RuboCop, gem and importmap audits, Brakeman and `bundle exec rspec` with
  847 examples, 0 failures. The Chrome 158 session-reset workaround now lives in
  `spec/support/chrome_storage_reset.rb`, and the gem and Ruby 3.4.13 security
  updates landed in their own commits. The migration was rolled back and
  re-applied in development. Desktop and 375px browser checks of `/`,
  `/services`, `/about`, `/process`, `/pricing`, `/contact`, the admin layout and
  sign-in showed no horizontal overflow. This work landed on `main` (9978f87)
  before `/complete` ran; see the completion note in the archive.

## Verify

The commands in AGENTS.md establish the RSpec gate, despite older scaffold notes
in coding-standards.md. Record actual results during implementation. The targeted
theme repair evidence below does not establish the broader content and visual
acceptance criteria.

1. Run focused coverage:
   `bundle exec rspec spec/requests/public/pages_spec.rb spec/system/homepage_spec.rb spec/system/public_navigation_spec.rb spec/system/public_layout_spec.rb spec/system/services_spec.rb`.
   Add focused coverage only for uncovered behavioral criteria above, including
   content preservation and the development-only guard where needed.
2. Run `bin/rubocop`, `bin/rails tailwindcss:build`,
   `bin/rails db:test:prepare` and `bundle exec rspec` as the final local checks.
3. With prepared development content, inspect `/`, `/services`, one service
   detail, `/about`, `/process`, `/pricing` and `/contact` on desktop and phone in
   both themes. Check keyboard focus, hero image loading, readable cards, contact
   mail link, reduced motion and back navigation. Capture visual evidence for
   layout claims that the browser specs do not prove.
4. Verify `bin/rails runner db/content/populate.rb` only against disposable
   development data, including a repeat run after edits. Record the preservation
   and environment-guard evidence; never run it against production.

Regular gates follow project settings: audit and Check are manual; independent
review is selected when sensitive, with automatic execution only when isolation
is supported; a small try guide is generated when testable. Implementation must
assess the actual publication-boundary changes before deciding the review gate.

## Theme-flash repair evidence

- Reproduced the defect in Chrome: a light-mode logo visit rendered the cached
  homepage as `nodeva-dark` before rendering `nodeva-light`.
- The toggle now updates the body's theme marker. Before every Turbo render, the
  current valid theme cookie overrides stale snapshot data; the incoming body
  marker and theme-button labels are synchronized before display. Layout defaults
  still apply when there is no valid saved preference.
- Browser regressions cover light and dark selections, logo clicks from the
  homepage and About page, every Turbo render's theme, and subsequent reloads.
- Verification on 2026-11-02: focused navigation/layout specs passed (16 examples);
  full `bundle exec rspec` passed (853 examples); `bin/rubocop --cache false`
  passed (228 files); both changed JavaScript files passed Node syntax checks;
  `bin/rails tailwindcss:build` and `git diff --check` passed.
- This targeted presentation repair does not select sensitive independent review.
  No independent-review request is active; audit and Check remain manual. The
  broader work's review-gate assessment and three unchecked steps remain pending.

## Try the theme repair

Reload once to load the updated JavaScript. Switch to light mode, then click the
Nodeva logo on the homepage and after visiting About. Repeat in dark mode, then
reload. The selected theme should stay visible throughout, and the toggle should
offer the opposite mode.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":13338,"specSha256":"1177307952eb288248968601458471a59d5c37bebe33a68348588f57c300e0a2","branch":"refs/heads/fix/homepage-content-and-rendering","head":"399fbba5fb2fc431295a93448302d2ca9cfc33f5","baseRef":"refs/heads/main","baseCommit":"399fbba5fb2fc431295a93448302d2ca9cfc33f5","sourceTree":"ee03d7cb86cbe1e188a3a1281a19763ada693ce5","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** 399fbba5fb2fc431295a93448302d2ca9cfc33f5
**Base commit:** 4c9c5330c77e3eec3714e68d3a2172c8aa496188
**Base ref:** commit 4c9c533 (local main before this fix landed; out of band, see note)
**Spec hash:** 1177307952eb288248968601458471a59d5c37bebe33a68348588f57c300e0a2
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-01T23:50:18Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-01T23:53:26Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

### Handoff

Review the active spec and the complete `4c9c533..399fbba` delta in a fresh
isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Do not edit product code, accept findings, or reuse the existing findings as the review scope.

**Out-of-band note:** this fix was squash-merged into local `main` (9978f87)
before `/complete` ran, so `merge-base(main, HEAD)` equals `HEAD` and the
standard `main`-based range is empty. The user chose to review the real range
from `main` before the fix (4c9c533) to the current tip, which also includes
the follow-up commits 51213eb (.gitignore), a3f2fd2 (Chrome 158 spec support)
and 399fbba (gem and Ruby security updates). The working tree differs from the
target only in the tracked spec, whose exact bytes match `Spec hash`. This
receipt cannot satisfy Complete's standard freshness checks and is archived as
an out-of-band review.

### Commands

- `git rev-parse HEAD`: pass (equals Target commit 399fbba5fb2fc431295a93448302d2ca9cfc33f5)
- `shasum -a 256 blueprint/context/current-feature.md`: pass (equals Spec hash)
- `git status --porcelain --untracked-files=all`: pass (only the spec and review.md differ; no untracked files)
- `git merge-base main HEAD`: returns HEAD, as the out-of-band note states; the standard base-ref freshness check is superseded by that note
- `RBENV_VERSION=3.4.13 bin/rubocop`: pass (232 files, no offenses)
- `RBENV_VERSION=3.4.13 bin/brakeman --no-pager --quiet`: pass (0 warnings, 0 errors)
- `RBENV_VERSION=3.4.13 bin/bundler-audit`: pass (no vulnerabilities; local advisory database, not updated)
- `RBENV_VERSION=3.4.13 bundle exec rspec`: pass (847 examples, 0 failures, including system specs)
- `RAILS_ENV=test bin/rails runner` route recognition probe: pass (`/aboutx` and `/xcontact` are not routed; the slug allowlist is anchored)
- `bin/importmap audit`: unavailable (needs network access to the npm registry; not run)

### Evidence

- Reviewed the complete `4c9c533..399fbba` delta (74 files) across all four lenses. The request and findings files were excluded from the code scope.
- Publication boundary: `Public::PagesController` loads only `Page.published` and `page_sections.published`. `show` uses `find_by!` behind a fixed route allowlist, so drafts and unknown slugs return 404. The homepage falls back to the agency name with no sections exposed. Portfolio, testimonial and FAQ sections are always dropped. Covered by `spec/requests/public/pages_spec.rb`.
- Output safety: plain CMS fields go through ERB escaping. Rich text renders through Action Text's sanitizer. CTA links pass through `public_content_link_to`, which re-checks `LinkUrlValidator` at render time; a spec stores `javascript:`, `//` and `data:` URLs that bypass validation and expects no anchors. Legal footer links use `public_page_path`. Brakeman is clean.
- Migration `RetireFooterContent`: it deletes footer navigation links, narrows the location check constraint and drops `tagline` and `footer_text`. The spec explicitly authorizes this, and the migration comments it as not restoring data on rollback. There are no remaining code, factory or seed references to the removed columns or location. Admin navigation now forces `location: "header"` and scopes lookups to header links.
- Theme removal: the `theme` cookie writer, `theme_name` helper, toggle partial, Stimulus controller and Turbo sync are gone. Every layout hard-codes `nodeva-dark`, so no cookie value now reaches markup.
- Content script `db/content/populate.rb`: it aborts outside development before any write and runs in one transaction. It skips edited pages, services, settings and links, and keeps legal and unavailable content as drafts. `spec/tasks/content_population_spec.rb` covers this against the isolated test database. The script was not run against the development database during this review.
- Performance: sections preload rich text and media blobs, and services use `with_attached_image`. A constant-query request spec covers added sections and services. Header links and legal pages each take one memoized query per request.
- Tests: no skipped, focused or placeholder examples were added. `spec/support/chrome_storage_reset.rb` swaps only Capybara's `Storage.clearDataForOrigin("*")` call for a cookie clear. The app's JavaScript uses no local or session storage.
- Dependency updates: Rails 8.1.4.1, rack 3.2.9, nokogiri 1.19.7, loofah, rails-html-sanitizer, puma and others, with no new gem sources. `.ruby-version`, the Dockerfile, AGENTS.md and the decisions doc agree on Ruby 3.4.13.

### Findings

- F-27 [P3] open: the homepage hero always shows the demo, but the admin hint and the content script still treat its image as shown
- F-28 [P3] open: `docs/design-system.md` still lists footer links in the footer
- No P0 or P1 findings.

### Remaining risk

- `bin/importmap audit` was not run (needs network access), so JavaScript pin advisories were not checked in this review.
- `bin/bundler-audit` used the local advisory database without `--update`, so advisories published after its last update are not covered.
- Check was not required and was not run. No manual browser inspection of desktop or phone layouts was made beyond the passing system specs.
- `db/content/populate.rb` was verified only through specs on the test database, not against real development data.
- The migration permanently deletes footer links and the tagline and footer-text values, and rollback does not restore them. This is authorized by the spec. Deploying it while old code still runs could briefly break settings writes, because the columns are removed without `ignored_columns`. That only matters if a production database with live traffic exists.
- `docs/PRD.md` and `docs/project-plan.md` still describe light and dark themes. `docs/decisions.md` already flags them for the owner to update.
- This receipt reviews an out-of-band range (`4c9c533..399fbba`) because the work already landed on local `main`. It cannot satisfy Complete's standard merge-base freshness check.

## Try it now

Start the app with `bin/dev` (or reuse a running server) and sign out if needed.

1. Open `/`. The hero shows the interactive demo. Switch the Enquiries, Job admin
   and Client updates tabs, then press **With Nodeva**: each row's status changes
   in place and the chip reads "All on track".
2. Narrow the window below 640px. The demo tabs become an "Example problem"
   dropdown, and the Contact button moves to the end of the mobile menu.
3. Visit `/about`, `/process`, `/pricing`, `/contact` and `/services`. Each opens
   with a dark title band and breadcrumb, and the footer is a single slim bar.
4. Sign in as an administrator. Admin is dark with no theme toggle; Settings has
   no tagline or footer text, and Navigation manages header links only.
