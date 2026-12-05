# Fix: TechDrive V2 Volt redesign

**Type:** Fix
**Status:** verified
**Branch:** fix/techdrive-v2-volt-redesign

## The problem

The site and app carry two unrelated looks: the public site is in the light
Cobalt system (`design.md`, `public-site.css`) and admin, portal and sign-in
are in the dark navy and teal Nodeva theme (`application.css`). The owner
approved a new TechDrive identity, V2 "Volt", on the design canvas: a new
logo, palette and type, and one look across the public site and the app.

Reference: the V2 page of the "TechDrive modern app design" canvas
(Brand, Home, Sign in, Client portal, Admin artboards).

## The fix

Replace the brand system, not the product. Every page keeps its routes,
CMS content, section kinds, forms and behaviour; only identity, tokens and
layout styling change.

- **Identity.** The road-T mark (a horizon bar over a road with lane
  markings) on a rounded tile, with a lowercase `techdrive` wordmark in
  Geist 650. Volt tile and ink glyph on dark; ink tile and volt glyph on
  light.
- **Palette.** Ink `#0A0D12`, graphite surfaces `#11151C` / `#191E27`,
  fog text `#EDF0F4`, paper `#F5F6F8`, volt accent `#D2FF3C` (fills only,
  always with ink text; never as text on light), signal blue `#2F6BFF`
  for in-progress, amber `#FF7A1A` for attention. Every text pair at
  least 4.5:1.
- **Type.** Bricolage Grotesque for headings, Geist for body and UI,
  Geist Mono for IDs, labels and timestamps. Self-hosted (ADR-019),
  Fontsource 5.3.0 Latin variable files, SIL OFL.
- **Signature.** The route: four stops on a line, filled to the current
  stop. It replaces the Cobalt character field, which is removed
  (`field_controller.js`, its canvases and the pause toggle).

Must not break: CMS-managed copy (templates add no marketing copy),
WCAG 2.2 AA (contrast, visible focus, 44px targets, reduced motion), the
sign-in, MFA, invitation and password flows, admin content editing, and
the existing specs' intent.

Out of scope: projects, requests, approvals and the delivery board shown
on the canvas. They need data the app does not have yet and belong to the
planned project-delivery features. The portal keeps its current dashboard
in the new style.

## Build steps

- [x] 1. **Identity and fonts.** New logo partial and mailer logo; regenerate
   `icon.png`, `apple-touch-icon.png`, `favicon-32.png` from the mark;
   PWA manifest colours; add Bricolage Grotesque, Geist and Geist Mono;
   remove the faces nothing uses afterwards.
   Done when: every layout shows the new mark and wordmark and no
   stylesheet references a removed face.
- [x] 2. **App theme (admin, portal, sign-in, account, MFA).** daisyUI theme and
   `:root` tokens to the Volt dark palette; headings, labels and sidebar
   to the new type; sidebar active item on a graphite fill with volt
   counts; auth layout as a centred graphite card over ink with a faint
   grid.
   Done when: `spec/design/theme_contrast_spec.rb` passes and the app
   screens match the canvas styling.
- [x] 3. **Public site.** `public-site.css` tokens to V2. Dark header and hero
   with a faint grid; the homepage demo restyled as a graphite window on
   the ink hero (its rows keep their status text; the route lives in
   `process_steps`); `process_steps` drawn as the route; services
   grid with the first service as a dark feature card; `cta` as the volt
   band with ink buttons; ink footer. Remove the character field.
   Done when: home, services, a service and each supporting page render
   in V2 at 1440px and 375px with no horizontal scroll.
- [x] 4. **Docs and specs.** Rewrite `design.md` and the colour and type parts
   of `docs/design-system.md` for V2; update specs that assert Cobalt
   classes, field markup or the old logo (the public layout system spec's
   surface colours were updated in step 8).
   Done when: `bin/ci` passes.

### Scope extension (owner, 2026-12-05): match the canvas, remove the old designs

The owner asked for the home page to match the V2 Home artboard and for every
old layout and design to go. Owner decisions: a fixed home page with the
canvas copy (no longer CMS sections); the demo replaced by the canvas's
live-projects panel; no intro, reasons or FAQ sections on the home page; the
V1 canvas page and `.hallmark/` deleted.

- [x] 5. **Fixed V2 home page.** `public/pages/home` renders the canvas: ink
   hero (pill, headline, line, two actions, three checks, the example
   live-projects panel with route tracks), "How we work" route, services
   bento from published services (first as the lead card, an icon per
   service, a volt "Not sure what you need?" card), the dark client-portal
   section with the phone view, and the volt close band. Page SEO still
   comes from the home `Page` record. Remove the demo (partial, controller,
   helper, CSS, specs); the hero section kind no longer has a demo branch;
   admin explains that the home page's sections are not shown; the content
   task stops seeding home sections and labels the contact link "Start a
   project".
   Done when: `/` matches the artboard at 1440px and reads cleanly at 375px.
- [x] 6. **Chrome to the canvas.** Header without the banner strip, with a
   "Sign in" link; footer with the logo and line, Services and Explore
   columns, contact and social when set, and the legal row; no mast.
   Done when: every public page uses the new header and footer.
- [x] 7. **Remove the old designs.** The unused Nodeva images, the earlier
   tool's provenance comments in `application.css`, the `.hallmark/` folder
   and the V1 page of the design canvas.
   Done when: nothing in the repository or the canvas describes Cobalt or
   the Nodeva look.
- [x] 8. **Specs and docs.** Point section-rendering specs at a supporting
   page, rewrite the home and layout specs for the fixed page and new
   chrome, update the hint texts, docs and content README.
   Done when: `bin/ci` passes.

### Scope extension 2 (owner, 2026-12-05): match the design pages, remove old pages

Owner decisions: match the look of the Sign in, Client portal and Admin
artboards around the screens that exist (no projects data); remove About,
Process, Pricing, Contact, the services list and service pages, the admin
styleguide and the dev layout previews. The public site becomes the home page
plus the privacy and terms pages.

- [x] 9. **Remove the old pages.** Routes, controllers, views, policy and
   specs for the services pages, the four supporting pages, the styleguide
   and the layout previews; `Page::SYSTEM_PAGES` keeps home, privacy and
   terms (existing rows for the others stay in the database, unlisted). The
   home page links in-page (`#how`, `#services`, `#portal`, `#contact`);
   "Start a project" and "Book a call" email the contact address; service
   cards and footer services are no longer links; the content task seeds the
   in-page header links and only home content.
   Done when: no route, link or view points at a removed page.
- [x] 10. **Sign in like the artboard.** An ink page with a top bar (logo,
   "Back to website"), the "Welcome back" card, a show-password button,
   "Forgot password?" above a full-width volt "Sign in", and "New to
   TechDrive? Get in touch" below the card.
   Done when: `/login` matches the artboard apart from features the app
   lacks (sign-in links by email).
- [x] 11. **Portal and admin look.** The artboards' sidebar footer (the
   signed-in person), dashboard headers (date eyebrow, large heading) and stat
   cards with real counts on the admin dashboard; the portal keeps its empty
   state, restyled. The portal gets the artboard's light canvas: a second
   daisyUI theme, `nodeva-portal`, on `<body>` (Turbo swaps the body, not
   `<html>`), with the sidebar kept `nodeva-dark`.
   Done when: both dashboards read like the artboards with real content.
- [x] 12. **Specs.** Move the component, form, rich-text, toast, confirm and
   app-shell system specs onto real admin screens (the dropdown, modal and
   toast pair, which no screen uses yet, are placed on the dashboard by
   `inject_component`); retarget page, SEO, navigation and content specs to
   the privacy page; delete specs for removed pages.
   Done when: `bin/ci` passes.

### Follow-ups (owner, 2026-12-05)

- [x] 13. **Turbo visits between the app and the public site.** Following the
   admin logo to `/` showed the home page unstyled: Turbo swaps `<body>` but
   keeps `<html>` (it only updates `lang`), and the public tokens were keyed to
   `data-scheme="lp"` on `<html>`. They now key off the body
   (`html:has(> body.lp-site)`), so the styles follow the page both ways.
   Done when: admin logo to home, and home to sign-in, look right without a
   reload.
- [x] 14. **Old header links and the favicon.** A migration
   (`ReplaceOldHeaderLinks`) deletes the old design's header links (Home and
   links to the removed pages) and, if the header is then empty, adds How we
   work, Services, Client portal and Contact. The favicon is the road-T mark
   as `favicon.ico` (16, 32, 48px) and `icon.svg`, replacing `favicon-32.png`.
   Done when: `bin/rails db:migrate` leaves the four section links, and the
   tab shows the mark.

- [x] 15. **Admin sidebar to the design, content screens removed.** Owner
   decisions: remove every website content screen (Pages, Services, FAQs,
   Navigation, Media), deleting routes, controllers, concerns, the content
   policy, views and their specs (tables and rows stay); list the design's
   unbuilt screens (Delivery board, New enquiries, Projects, Clients, Time
   and reports) dimmed and tagged "Soon"; Staff becomes Team. The sidebar
   takes the artboard's spacing, type and colours, and the admin dashboard's
   cards count the team and clients instead of website content.
   Done when: the admin sidebar matches the artboard and the removed screens
   answer 404.

## Verify

- `bin/ci` passes (RuboCop, audits, Brakeman, RSpec including system specs).
- `bin/dev`, then check `/`, `/privacy`, `/login`, `/admin` and `/portal` at
  1440px and 375px: new logo, Volt palette and fonts, the portal's light
  canvas; nothing overflows. `/services`, `/about`, `/process`, `/pricing`,
  `/contact`, `/admin/styleguide` and `/dev/layouts/admin` answer 404.
- In an existing database, `bin/rails db:migrate` replaces the old header
  links with the home page's section links.
- From the admin, follow the logo to `/`: the home page is fully styled
  without a reload.
- Tab through the home page and sign-in: focus is always visible (volt
  ring on dark, ink ring on light).
- With reduced motion on, nothing animates.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":10601,"specSha256":"068b3395a993f2f70609086d5da8fc2f22c0913d6ba5ad95ba6e3aa710196501","branch":"refs/heads/fix/techdrive-v2-volt-redesign","head":"d97cf00e1b9c80e14abb52d057df8ab383c9f4a9","baseRef":"refs/heads/main","baseCommit":"4054a8524fef7cd5ff2cc0a837ed8e97f829255f","sourceTree":"415dbf8fd0ecd9117fe913680c3054d92430d17b","landing":"local-merge","absentOptional":[]} -->

## Findings

### techdrive-v2-volt-redesign/F-27 [P3] closed - The homepage hero never shows its image, but admin and the content script still treat it as shown

**File:** app/views/public/pages/_section.html.erb:3 (also app/views/admin/page_sections/_form.html.erb:32, db/content/populate.rb:96)
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** `demo = section.kind == "hero" && section == @hero_section` makes the first homepage hero always render the interactive demo. Its `media_asset` is still eager-loaded but never displayed. That matches spec step 4 ("demo ... in place of the hero artwork"). However, the section form still says the image is "Shown on desktop screens only", and `PageSection::KIND_DESCRIPTIONS["hero"]` still says "an image shown on desktop". So a content manager who picks an image for the homepage hero sees nothing change. `db/content/populate.rb` also creates the "Nodeva coding laptop" media asset and attaches it to the homepage hero, where it never appears. No data is exposed or lost; the problem is a misleading admin contract.
**Suggested fix:** Update the hero form hint and kind description to say the image is used only on supporting pages, because the homepage shows the demo. Optionally, stop attaching the hero image in `populate.rb`. No current requirement is lost.
**Resolution:** Fixed by fix/hero-image-hint-and-footer-docs: the hero image hint and the hero kind description now say the homepage hero shows the interactive demo and the image appears only on other pages; the content script no longer creates or attaches the homepage hero artwork, and `nodeva-hero.jpg` and its README entries are removed. Awaiting `/audit` to close. Closed 2026-12-05 by /audit independent (target d97cf00): the demo, `@hero_section` and the admin section form are gone, `PageSection::KIND_DESCRIPTIONS["hero"]` now matches `_section.html.erb` (the image shows below the band on desktop on the pages that render sections), and `db/content/populate.rb` attaches no hero image. The original defect is gone and the change introduced no new one.

### techdrive-v2-volt-redesign/F-28 [P3] closed - The design system doc still lists footer links in the footer

**File:** docs/design-system.md:198
**Found:** 2026-12-02 by /audit independent (scope: current; lens: quality)
**Why it matters:** The `RetireFooterContent` migration deletes footer links and restricts `navigation_links.location` to `header`. The layout now renders only contact, social, legal and sign-in content in the footer. The public layout list in the design doc still reads "Footer: footer links, contact details, social links from `site_settings`, legal links". This is the only remaining stale footer line in the doc. `docs/database-schema.md` and `docs/decisions.md` were updated.
**Suggested fix:** Replace the line with the slim-bar contract: copyright, published legal pages, sign in/out, plus contact (phone, address) and social columns when set. No current requirement is lost.
**Resolution:** Fixed by fix/hero-image-hint-and-footer-docs: the design-system footer line now describes the slim bar (copyright, published legal pages, sign in or out) with contact and social columns only when set. Awaiting `/audit` to close. Closed 2026-12-05 by /audit independent (target d97cf00): `docs/design-system.md:195` now describes the V2 footer (logo and line, Services, Explore, Contact and Follow columns when they have content, then the copyright, legal links and sign in or out), which matches `app/views/layouts/public.html.erb`.

## Independent review

**Status:** passed
**Target commit:** d97cf00e1b9c80e14abb52d057df8ab383c9f4a9
**Base commit:** 4054a8524fef7cd5ff2cc0a837ed8e97f829255f
**Base ref:** main
**Spec hash:** 068b3395a993f2f70609086d5da8fc2f22c0913d6ba5ad95ba6e3aa710196501
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-12-05T03:56:22Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-05T04:00:40Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

### Commands

- `bin/rubocop`: pass (210 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 security warnings, 0 errors)
- `bin/importmap audit`: pass (no vulnerable packages)
- `bin/bundler-audit`: fail (image_processing 1.14.0, two critical advisories; Gemfile and Gemfile.lock unchanged in 4054a85..d97cf00, so this is pre-existing and outside the delta)
- `bundle exec rspec`: pass (671 examples, 0 failures, system specs included)

### Evidence

- Preconditions verified: HEAD = d97cf00e1b9c80e14abb52d057df8ab383c9f4a9, `git merge-base main HEAD` = 4054a8524fef7cd5ff2cc0a837ed8e97f829255f, spec SHA-256 matches, spec is tracked (no snapshot), and only `blueprint/context/review.md` differed from the target.
- Reviewed all 166 files in `git diff 4054a85..d97cf00` against the spec's 15 steps: routes, deleted controllers, concerns and policies (no remaining references outside history docs), `ReplaceOldHeaderLinks` (SQL quoted, header-only delete, one-way by design and covered by `spec/migrations/replace_old_header_links_spec.rb`), new helpers, the password reveal builder, controller and partial, layouts, the Turbo body-keyed tokens, sign-in and auth views, the dashboards, CSS focus and reduced-motion rules, the content task, docs and specs.
- Security: no new input surface. `contact_mail_to` takes only the admin-set address, `account_detail`, `initials` and org names are ERB-escaped, `tag.attributes` gets literal values, and the remaining admin screens keep their policies. Removing the screens leaves nothing in the app that accepts uploads.
- Tests: new behaviour is covered by helper, form builder, migration, request and system specs (404s for removed paths, dashboard counts, sidebar Soon items, show-password toggle). No focused or skipped examples were added.
- Ledger: F-27 and F-28 closed after re-review; notes added to F-20, F-22 and F-26; F-32 and F-33 added (P3).

### Findings

- F-32 [P3] open: the "Manage content" staff permission still promises website editing (app/helpers/staff_members_helper.rb:5)
- F-33 [P3] open: the design docs still describe the removed homepage demo (docs/design-system.md:206, design.md:40, app/models/page.rb:1)
- F-27 [P3] closed; F-28 [P3] closed
- No P0 or P1 finding is open or fixed

### Remaining risk

- `bin/bundler-audit` fails on image_processing 1.14.0 (pre-existing; `app/views/active_storage/blobs/_blob.html.erb` still calls `representation` for rich-text attachments). This needs a separate dependency upgrade.
- Visual match to the V2 canvas at 1440px and 375px, focus-ring visibility and reduced motion were not inspected in a browser in this pass. Check was not required, and only the system specs and the contrast spec cover them.
- `ReplaceOldHeaderLinks` was run only through its spec on the test database, not against a copy of a real development or production database.
- Step 15 removes all admin editing of website content (pages, services, FAQs, navigation, media). This is an owner decision that overrides the spec's earlier "must not break: admin content editing"; content now changes only through `db/content/populate.rb` or migrations.

## Try it now

1. Run `bin/rails db:migrate`, then `bin/dev`, and open the site.
2. Home (`/`): the ink hero with the road-T logo and `techdrive` wordmark, the
   example live-projects panel, then "How we work", the services bento, the
   client-portal band and the volt close. The header links scroll to those sections.
3. `/services`, `/about` and `/admin/pages` now answer 404; `/privacy` opens on an ink title band.
4. `/login`: "Welcome back" on a graphite card; the eye button shows and hides the password.
5. Sign in as an administrator: the dark sidebar lists the "Soon" screens dimmed and
   the signed-in person at its foot; the dashboard shows four stat cards.
6. Sign in as a client: the portal opens on a light paper canvas beside the dark sidebar.
