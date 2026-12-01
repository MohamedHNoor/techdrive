# Fix: Homepage content and rendering

**Type:** Fix
**Status:** in progress (theme-flash repair verified; broader steps await verification)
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

- [ ] **2. Review and finish development content population.** Inspect
  `db/content/populate.rb`, its README and existing image assets. Verify the
  development guard, preservation of edited records and repeatability using
  disposable development data before touching an existing local content set.
  **Done when:** an empty development CMS gains the intended homepage, supporting
  pages, seven services and working navigation; a second run adds no duplicates
  and preserves edited copy, settings and links; non-development execution exits
  before writes; legal and unavailable content stays unpublished. Image alt text
  describes the illustrative artwork and contact details agree with settings.

- [ ] **3. Review and finish public presentation and navigation.** Verify the
  shared service cards, theme-aware hero/footer, responsive layout, reveal
  lifecycle and Turbo transitions. Keep the design documentation consistent with
  the reviewed behavior and flag any remaining conflict with the planning docs.
  **Done when:** desktop and phone layouts are usable in both themes; the hero
  artwork appears only at desktop width; service details are accessible with
  keyboard focus and touch; CTAs reach the intended pages; content remains visible
  after Turbo back navigation; reduced motion avoids decorative animation; links
  still work without view-transition support; existing public navigation and
  service detail behavior pass their regression checks.

- [ ] **4. Landing layout redesign (requested 2026-12-02).** Rework the public
  layout and homepage sections to follow the reference layout of
  algotradinghub.io, keeping Nodeva's own logo, fonts, teal accent and CMS copy:
  floating pill header with a contact CTA, an always-dark hero with an oversized
  headline, split subheading/CTA row and an interactive demo with clearly
  labelled example data (tabs for enquiries, job admin and client updates,
  each switchable between "the problem" and "with Nodeva"; no real clients,
  results or metrics) in place of the hero artwork, alternating
  page/band sections with mono kickers, two-column section heads, image-led service cards with always-visible details (shared with `/services`, a lone last card laid out wide), process
  steps as a four-column grid, reasons and highlights as label/description
  rows, and an always-dark closing CTA that runs into a dark footer. The
  The whole site becomes dark only (public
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
  **Evidence 2026-12-02:** after removing the light theme, full
  `bundle exec rspec` 842 examples, 0 failures (light contrast and toggle
  examples removed),
  run with a local scratchpad-only patch because Chrome 158 rejects Capybara
  3.40's `Storage.clearDataForOrigin` origin `*` during session reset (every
  system spec, including unrelated admin specs, errors without it).
  `bin/rubocop` clean; JS syntax checks and `git diff --check` pass. Desktop
  and 375px checks in the browser showed no horizontal overflow.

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
