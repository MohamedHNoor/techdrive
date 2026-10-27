# Feature: Pages, sections and navigation

**From build-plan:** feature 11
**Build attempt:** 1
**Status:** verified
**Branch:** feature/pages-sections-and-navigation
**Fixes:** F-24

## Goal

Let content managers edit the public site's pages, homepage sections and navigation without code changes (P2-06, P2-07, PRD §15). This covers:

- the seven system pages, seeded as empty drafts, with their title and SEO fields
- ordered sections of eleven kinds, each with its own editor
- draft/published state with audited publish and unpublish
- header and footer links rendered in the public layout, with the footer's contact and social details from site settings

It also repairs F-24: rich text must not carry raw images.

## In scope

- **F-24:** `CmsRichText` refuses any `<img>`, as well as attachments.
- **Pages:**
  - the `pages` table and `Page` model
  - the system pages `home`, `about`, `process`, `pricing`, `contact`, `privacy`, `terms`, created as drafts by the migration, so every environment has them
  - `/admin/pages` lists them; edit changes the title, SEO title and SEO description
  - pages can't be created or deleted, and their slugs are fixed
- **Sections:**
  - the `page_sections` table and `PageSection` model, with eleven kinds and validation by kind (fields and `items`)
  - new, edit and delete under a page, with a form that shows only the fields its kind uses
  - move up and down
  - an optional image from the media library
- **Navigation links:**
  - the `navigation_links` table and `NavigationLink` model
  - `/admin/navigation_links` grouped by header and footer, with new, edit, delete, and move up and down within a location
- **Publishing:**
  - publish and unpublish for pages, sections and links, each through its own small `publication` resource
  - every change writes a `content.published` or `content.unpublished` audit row
- **Link safety:** one shared rule for CTA and link URLs: a relative path or `https://`.
- **Public layout:**
  - the header shows published header links
  - the footer shows published footer links, the site settings tagline, contact details, address, social links and footer text, plus the agency name in the copyright line
  - links that open in a new tab say so to screen readers
- **Media:** an image used by a section can't be deleted. The library explains why instead of raising an error.
- **Navigation:** "Pages" and "Navigation" sidebar entries for content managers.
- **Status badges:** `published` maps to the success badge.

## Out of scope

- Public rendering of pages and sections, hiding empty sections, the homepage assembly, the hero layout, legal-page warnings and draft preview (`?preview=1`). These are features 15 (P2-12, P2-13) and the preview item of the P2 plan.
- Services, portfolio, testimonials and FAQs (features 12 to 14). The `services`, `featured_portfolio`, `testimonials` and `faqs` section kinds hold only their heading and subheading now; feature 15 fills them from those records.
- Creating or deleting pages, and custom pages beyond the seven.
- Drag-and-drop ordering. Move up and down is the keyboard-friendly way to reorder.
- Caching the public navigation queries.

## Build loop

`workflow.stepReview` is `feature` and checkpoint commits are disabled. Build every step in order with its focused specs, then run the full suite, RuboCop and Brakeman once, and present one review packet. This adds migrations, permission-gated content screens, audited publishing and public output from stored URLs, so the independent review gate (`when-sensitive`) applies before `/complete`.

## Build steps

- [x] **1. F-24: no raw images in rich text.**
  - In `CmsRichText`, also add the error "can't contain images; use the media library" on the field when the body contains an `img` element (`body.fragment.find_all("img")`).
  - Mark F-24 `fixed` in `blueprint/context/findings.md`, with the resolution.
  - **Done when:** the concern spec shows that a body with `<img src="https://tracker.example/p.png">` is invalid and that plain text, headings, lists and links are still valid.

- [x] **2. Link URLs, migrations and models.**
  - **`LinkUrlValidator`** (`app/validators/link_url_validator.rb`, `validates :url, link_url: true`):
    - accepts a relative path that starts with a single `/` and contains no whitespace or backslash, or an `https://` URL with a host
    - refuses `//host`, `http://`, `javascript:`, `mailto:`, `data:` and anything over 255 characters
  - **Migration `create_pages`**, with the columns from `docs/database-schema.md` §3:
    - `slug` unique, `title`, `status` (default `draft`, check `IN ('draft','published')`), `published_at`, `seo_title`, `seo_description`, `system` (default false)
    - inserts the seven system pages as drafts (`system = true`) with the titles Home, About, Process, Pricing, Contact, Privacy Policy, Terms and Conditions; `ON CONFLICT (slug) DO NOTHING`
  - **Migration `create_page_sections`:**
    - `page_id` FK `ON DELETE CASCADE`
    - `kind` with a check on the eleven kinds; `position`; `status` (check)
    - `heading`, `subheading`, the four CTA columns
    - `media_asset_id` FK `RESTRICT`
    - `items jsonb NOT NULL DEFAULT '[]'`
    - index `(page_id, position)`
    - `body` is Action Text, with no column
  - **Migration `create_navigation_links`:**
    - `location` (check `header`/`footer`), `label`, `url`, `position`, `new_tab` (default false), `status` (check)
    - index `(location, position)`
  - **`Page`:**
    - `include Publishable`; `has_many :page_sections, -> { ordered }`
    - validates title (at most 120 characters) and the SEO fields (title at most 70, description at most 160)
    - `slug` and `system` are never assigned from forms
  - **`PageSection`:**
    - `include Publishable, Positionable, CmsRichText`; `positionable scope: :page_id`; `cms_rich_text :body`
    - `belongs_to :page`; `belongs_to :media_asset, optional: true`
    - `KINDS` is a frozen hash from each kind to the fields its editor shows (see Data / contracts)
    - fields a kind doesn't use must be blank: `items` is `[]`, there's no body, no image, and so on
    - headings at most 120 characters, subheadings at most 300
    - CTA labels at most 40 and required when their URL is present, and the reverse
    - CTA URLs use `link_url: true`
  - **`items`** for `highlights`, `process_steps` and `reasons`:
    - an array of at most 8 `{ "title", "description" }` hashes with no other keys
    - title required, at most 80 characters; description at most 300 characters, plain text
    - other kinds require `[]`
    - the form submits 8 fixed rows, and fully blank rows are dropped
  - **`NavigationLink`:**
    - `include Publishable, Positionable`; `positionable scope: :location`
    - `LOCATIONS = %w[ header footer ]`
    - label required, at most 40 characters; `url` required with `link_url: true`
    - scope `for_location(location)` = `published.where(location:).ordered`
  - **Done when** model specs cover:
    - every validator case
    - `Page.ensure_system_pages!` creates the seven pages once and is idempotent
    - each kind's allowed and refused fields
    - the item rules
    - CTA pairing
    - the database check constraints
    - section and link ordering

  > The migration's insert covers databases built by migrating, but `db:schema:load` and `db:test:prepare` skip migration data. So `Page::SYSTEM_PAGES` plus `Page.ensure_system_pages!` (idempotent, `insert_all` with `unique_by: :slug`) is the source of truth. The migration inserts the same values in SQL, `db/seeds.rb` calls `ensure_system_pages!`, and specs call it where they need the pages.

- [x] **3. Publishing with audit.**
  - The `PublishesContent` controller concern provides `create` (publish) and `destroy` (unpublish):
    - each authorizes `update?` with `Admin::ContentPolicy`
    - each calls `publish!`/`unpublish!` and writes `content.published` / `content.unpublished` in one transaction, with actor `Current.user`, auditable the record, and metadata `{ type: record.class.name }`
    - repeating an action is a no-op with no audit row
    - each redirects back to the record's admin page with "Published." / "Moved to drafts."
  - Routes:
    - `resource :publication, only: %i[ create destroy ]`, nested under pages, sections (`/admin/pages/:page_id/sections/:section_id/publication`) and navigation links
    - `resource :position, only: :update` (`direction=up|down`), nested under sections and navigation links
  - Controllers: `Admin::Pages::PublicationsController`, `Admin::PageSections::PublicationsController`, `Admin::PageSections::PositionsController`, `Admin::NavigationLinks::PublicationsController`, `Admin::NavigationLinks::PositionsController`.
  - Shared concerns:
    - `ManagesContent` authorizes every content action with `Admin::ContentPolicy` before any lookup and provides the scoped lookups
    - `MovesContent` handles `direction=up|down`
    - `PublishesContent` locks the record (`with_lock`) before comparing its status
  - **Done when** request specs show, for each record type:
    - publish and unpublish change the status and write exactly one audit row
    - a repeat writes none
    - staff without `can_manage_content` get 403 and nothing changes
    - a section of another page gives 404
    - an unknown direction gives 422 and nothing moves

- [x] **4. Pages admin.**
  - `Admin::PagesController` `index`, `edit` and `update`, using `Admin::ContentPolicy` and its scope:
    - `index` lists the seven pages in `SYSTEM_PAGES` order, with a status badge and section count, using one query for the counts
    - `edit` shows the page form (title, SEO title, SEO description), a Publish or "Move to drafts" button, and the page's sections in order, each with its kind label, heading, status badge, Edit, move up and down, and Delete (with `turbo_confirm`)
    - with no sections, the page shows an empty state with "Add section"
  - Add "Pages" (`doc` icon) and "Navigation" (`layout` icon) to the admin sidebar when `Admin::ContentPolicy#index?` allows them.
  - **Done when** request specs show:
    - content managers and the administrator can list, edit and save
    - invalid input gives 422 with inline errors
    - `slug` and `system` in the params are ignored
    - staff without the flag get 403
    - the counts query stays flat

- [x] **5. Section editors.**
  - `Admin::PageSectionsController` `new`, `create`, `edit`, `update` and `destroy`, nested under pages. Sections are found only through `page.page_sections` on a scope-found page.
  - `new` takes `?kind=` from `PageSection::KINDS`; an unknown kind gives 404. The edit form never changes the kind.
  - The page's edit screen offers "Add section" as a list of kinds with one-line descriptions.
  - `_form` renders only the fields in `KINDS[kind]`:
    - text fields; the rich text `body`; CTA label and URL pairs
    - an image `select` of media assets by title, with "No image"
    - 8 item rows, each a title field and a description textarea, labelled "Item 1"… for screen readers
  - Success redirects to the page's edit screen with "Section added." / "Section saved." / "Section deleted."; failure is 422 with the error summary.
  - **Done when:**
    - Request specs cover create and edit for every kind, an invalid CTA URL, items over the limit, an image picked, deleting, and 404s for an unknown kind or another page's section.
    - A system spec adds a `process_steps` section with two items at 375 px and desktop width, then moves it up.

- [x] **6. Navigation links admin.**
  - `Admin::NavigationLinksController` `index`, `new`, `create`, `edit`, `update` and `destroy`:
    - `index` has "Header" and "Footer" groups, each ordered, with a status badge, the URL shown as text, a "New tab" badge, Publish/Move to drafts, move up and down, Edit and Delete
    - each group's empty state is "No header links yet" / "No footer links yet"
    - the form has location, label, URL (hint "A path like /services or a full https:// address") and a new-tab toggle
  - Changing a link's location puts it last in the new location. `Positionable` appends whenever the scope column changes.
  - **Done when** request specs show content managers can create, edit, reorder within a location (never across) and delete; an invalid URL gives 422; and staff without the flag get 403.

- [x] **7. Public header and footer.**
  - Replace `ApplicationHelper#public_nav_links` with published header links (`NavigationLink.for_location("header")`), used by the desktop and mobile navs:
    - `aria-current="page"` only for relative URLs that match the current path
    - a new-tab link gets `target="_blank" rel="noopener noreferrer"` and a visually hidden "(opens in a new tab)"
    - with no published header links, the nav lists are not rendered (the logo still links home)
  - The footer adds, from `SiteSetting.current` (the saved row, or unsaved defaults, so a public GET never writes) and published footer links, each only when present:
    - the tagline
    - footer links
    - the contact email as `mailto:`, the phone as `tel:` with spaces stripped, and the address with line breaks
    - social links with their network label (`SiteSetting::SOCIAL_LABELS`), opening in a new tab with `rel="noopener noreferrer me"`
    - the footer text
    - "© year agency name"
  - Everything is escaped text.
  - **Done when** request specs show:
    - only published links appear, in order, in both navs
    - a draft link is absent
    - the new-tab attributes and hidden text are present
    - empty settings render no empty headings or lists
    - stored hostile text is escaped
    - the public page's query count stays flat as links grow
    - the existing public layout specs still pass

- [x] **8. Media guard, docs and final gate.**
  - `Admin::MediaAssetsController#destroy`: when sections use the image, delete nothing and redirect back with the alert "This image is used by N section(s). Choose another image there first." (`ActiveRecord::InvalidForeignKey` is never raised to the user).
  - Docs:
    - `docs/authorization.md` §3.1 and §7: content publish/unpublish rows and the new routes
    - `docs/database-schema.md` §3: the `page_sections` kind-to-field table and the item shape
  - **Done when:**
    - A request spec shows the guard.
    - The route walk passes.
    - The full gate is green: `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`.

## Files / areas

- **Rich text:** `app/models/concerns/cms_rich_text.rb`, `spec/models/concerns/cms_concerns_spec.rb`, `blueprint/context/findings.md` (F-24)
- **Models and data:**
  - `app/validators/link_url_validator.rb`
  - `app/models/{page,page_section,navigation_link}.rb`
  - `db/migrate/*_create_{pages,page_sections,navigation_links}.rb`, `db/schema.rb`, `db/seeds.rb`
- **Controllers:**
  - `app/controllers/concerns/publishes_content.rb`
  - `app/controllers/admin/{pages,page_sections,navigation_links}_controller.rb`
  - `app/controllers/admin/pages/publications_controller.rb`, `app/controllers/admin/page_sections/{publications,positions}_controller.rb`, `app/controllers/admin/navigation_links/{publications,positions}_controller.rb`
  - `app/controllers/admin/media_assets_controller.rb`
- **Views:**
  - `app/views/admin/pages/{index,edit}.html.erb`
  - `app/views/admin/page_sections/{new,edit,_form,_items}.html.erb`
  - `app/views/admin/navigation_links/{index,new,edit,_form}.html.erb`
  - `app/views/layouts/public.html.erb`, `app/views/layouts/admin.html.erb`
- **Helpers:** `app/helpers/application_helper.rb`, `app/helpers/status_badge_helper.rb`
- **Shared:** `config/routes.rb`, `docs/authorization.md`, `docs/database-schema.md`
- **Specs:**
  - `spec/validators/link_url_validator_spec.rb`, `spec/models/{page,page_section,navigation_link}_spec.rb`
  - `spec/requests/admin/{pages,page_sections,navigation_links,publications}_spec.rb`, `spec/requests/admin/media_assets_spec.rb`
  - `spec/requests/public_layout_spec.rb`
  - `spec/system/page_sections_spec.rb`
  - `spec/factories/{pages,page_sections,navigation_links}.rb`

## Data / contracts

- **`pages`:**
  - `slug` is unique and fixed: `home about process pricing contact privacy terms`, in that order, in `Page::SYSTEM_PAGES`
  - `status` is `draft`/`published`; `published_at` is present exactly when published (Publishable)
  - every page is `system = true`; there's no create or destroy route
- **`page_sections`.** Kinds and the fields each editor shows (all others must be blank):

| Kind | Fields |
|---|---|
| `hero` | heading, subheading, CTA, secondary CTA, image |
| `intro` | heading, body |
| `highlights` | heading, subheading, items |
| `services` | heading, subheading |
| `featured_portfolio` | heading, subheading |
| `process_steps` | heading, subheading, items |
| `reasons` | heading, subheading, items |
| `testimonials` | heading, subheading |
| `faqs` | heading, subheading |
| `cta` | heading, body, CTA |
| `text` | heading, body |

  - A heading is required for every kind except `text`.
  - `items` is `[{"title": "…", "description": "…"}]`, up to 8, plain text.
  - `media_asset_id` uses `RESTRICT`; deleting a page cascades to its sections, but pages can't be deleted.
- **`navigation_links`:** `location` is `header`/`footer`; `position` is scoped by location; `url` is a relative path or `https://`; `new_tab` is a boolean.
- **Audit:** `content.published` / `content.unpublished`, with actor `Current.user`, auditable the page, section or link, and metadata `{ type: }`.
- **Authorization:** every route here uses `Admin::ContentPolicy` (the administrator, or staff with `can_manage_content`). Records come only through its scope, and sections only through their scope-found page. Everyone else gets 403 before any lookup.
- **Routes:**

| Verb | Path |
|---|---|
| GET | `/admin/pages`, `/admin/pages/:id/edit` |
| PATCH | `/admin/pages/:id` |
| POST, DELETE | `/admin/pages/:page_id/publication` |
| GET, POST | `/admin/pages/:page_id/sections/new?kind=`, `/admin/pages/:page_id/sections` |
| GET, PATCH, DELETE | `/admin/pages/:page_id/sections/:id(/edit)` |
| POST, DELETE | `/admin/pages/:page_id/sections/:section_id/publication` |
| PATCH | `/admin/pages/:page_id/sections/:section_id/position` |
| GET, POST, PATCH, DELETE | `/admin/navigation_links…` (no `show`) |
| POST, DELETE | `/admin/navigation_links/:navigation_link_id/publication` |
| PATCH | `/admin/navigation_links/:navigation_link_id/position` |

- **Public output:**
  - Stored URLs render only as `href` after `LinkUrlValidator` accepted them, so there's no `javascript:`.
  - Labels and settings render as escaped text.
  - `mailto:` and `tel:` are built from validated settings.

## Testing

- **Model and validator:** URLs, kinds and fields, items, CTA pairing, check constraints, ordering, the seeded system pages, F-24.
- **Request:**
  - pages, sections, links, publications and positions for the administrator, a content manager and staff without the flag
  - 404 scoping
  - audit rows
  - the media guard
  - the public header and footer, including escaping and new-tab attributes
- **N+1:** the page index counts; the public layout's link and settings queries.
- **System:** adding and reordering a `process_steps` section at 375 px and desktop width.
- **Security:** the route walk covers the new `/admin` routes automatically; hostile URLs are refused; stored text is escaped.

## Notes for the AI

- **Choices to confirm in review** (reversible, persisted but new):
  - the kind-to-field table above
  - 8 items, with a title of at most 80 characters and a description of at most 300
  - limits: headings 120, subheadings 300, labels 40, SEO title 70, SEO description 160
  - system page titles
- **Sidebar icons:** existing icon names are `home inbox funnel doc users folder check chat receipt card team layout chart cog building panel-left info success warning error chevron-down close`. Use `doc` for Pages and `layout` for Navigation.
- **Escaping:** labels, headings, item text, URLs (as text) and settings render only through `<%= %>` and `link_to`. Rich text renders only through Action Text.
- **Public queries:** the layout runs on every public page. Load the header and footer links in one query, split by location in Ruby, plus one settings query.
- **Positions:** moves go through `Positionable#move_higher!`/`move_lower!`; sections move within their page and links within their location.
- **Media guard:** check `PageSection.exists?(media_asset_id:)` before `destroy!`, and also rescue `ActiveRecord::InvalidForeignKey` for the race between the check and the delete.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":20638,"specSha256":"09af135708aae2bcc5ac77604f78df44fd1fd28569018eb9b68f3b9e0c3f236e","branch":"refs/heads/feature/pages-sections-and-navigation","head":"f04d20c961b13fcee55811ee70f0dec7c35b40b2","baseRef":"refs/heads/main","baseCommit":"92aefc41c1e982551ad1031e1617301fe898cc44","sourceTree":"c1dd20112d21ba8c3d841ab0ab8fa21abb13ddc7","landing":"local-merge","absentOptional":[]} -->

## Findings

### 11/F-24 [P3] closed - CmsRichText refuses attachments but keeps raw <img> tags, so hot-linked images bypass the media library

**File:** app/models/concerns/cms_rich_text.rb:12
**Found:** 2026-10-27 by /audit independent (scope: current; lens: security)
**Why it matters:** The concern states that "images come only from the media library". It only rejects Action Text attachments, and Action Text's sanitizer allows `<img src>`. A scratch model probe (run outside the repo and then deleted) showed that a body of `<p>Hi</p><img src="https://tracker.example/p.png">` is valid and renders the external image. Trix does not produce this markup, but a crafted POST to any future CMS form could. That would embed third-party tracking images on public pages and skip the media library's alt-text rule. No CMS form exists yet (feature 11 adds the first), and only authorized staff can write content, so this is a follow-up for feature 11 rather than a current exposure.
**Suggested fix:** In `cms_rich_text`, also add the error when the body contains an `img` element (for example, `public_send(name)&.body&.fragment&.find_all("img")&.any?`). Alternatively, sanitize `img` out before save. Add an example next to the existing attachment-refused spec. No current requirement is lost.
**Resolution:** Fixed in feature 11 step 1: `cms_rich_text` also adds "can't contain images; use the media library" when the body has any `img` element (`body.fragment.find_all("img")`). `spec/models/concerns/cms_concerns_spec.rb` refuses `<img src="https://tracker.example/p.png">` and keeps headings, lists, quotes and links valid. Awaiting re-review.
Closed 2026-10-27 by /audit independent (fresh subagent, claude-opus-5-5) against f04d20c: re-reviewed `app/models/concerns/cms_rich_text.rb:12-16`. Action Text 8.1.4 stores bodies through the Nokogiri HTML5 fragment parser, so the check sees the same elements the renderer will. A scratch probe (outside the repo, rolled back, then deleted) on a `text` section found `<img>`, `<IMG>`, `<image>` (normalized to `img`) and `<picture><source><img>` all invalid. `<svg><image>` and an inline `style` background stayed valid but render no image, because the sanitizer strips them. Headings, lists and links stay valid. The repair added no new defect.

## Independent review

**Status:** passed
**Target commit:** f04d20c961b13fcee55811ee70f0dec7c35b40b2
**Base commit:** 92aefc41c1e982551ad1031e1617301fe898cc44
**Base ref:** main
**Spec hash:** 09af135708aae2bcc5ac77604f78df44fd1fd28569018eb9b68f3b9e0c3f236e
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-27T06:00:48Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-27T06:05:00Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `92aefc41c1e982551ad1031e1617301fe898cc44..f04d20c961b13fcee55811ee70f0dec7c35b40b2` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`: pass. Freshness holds: HEAD and the merge base match the request, the spec hash matches, and only `blueprint/context/review.md` differs from the target.
- `bundle exec rspec`: pass (758 examples, 0 failures, none pending, system specs included)
- `bin/rubocop`: pass (212 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 security warnings)
- `RAILS_ENV=test bin/rails runner <scratch probe outside the repo>`: ran inside a rolled-back transaction, then the probe was deleted. Covered F-24 image vectors, `LinkUrlValidator` edge cases, and rich-text row creation.

## Evidence

- Reviewed the full `92aefc4..f04d20c` delta (57 files): the models, validator, migrations and schema, the controllers and the `ManagesContent`/`MovesContent`/`PublishesContent` concerns, views, layouts, helpers, routes, docs and specs. Also read the unchanged callers: `Publishable`, `Positionable`, `CmsRichText`, `Admin::ContentPolicy`, `ApplicationPolicy`, `Admin::BaseController`, `SiteSetting`, `MediaAsset` and `AuditLog`.
- Authorization: every new controller includes `ManagesContent`, whose `before_action` authorizes through `Admin::ContentPolicy` before any lookup. Records load only through `policy_scope`, and sections only through `find_page.page_sections`. Index actions satisfy `verify_policy_scoped`. Publications authorize `create?`/`destroy?` instead of the spec's `update?`; all of these resolve to `manage_content?`, so behavior is the same.
- Mass assignment: `page` permits only title and the SEO fields. Section params are built from `KINDS[kind]`, and the kind comes only from the `?kind=` allowlist (unknown kinds get 404). Link params are limited to location, label, url and `new_tab`.
- Public output: hrefs come only from `LinkUrlValidator`-accepted URLs. The probe confirmed that `//host`, `/\host`, `http:`, `https:host`, `javascript:`, `mailto:`, `data:` and whitespace are refused. Labels and settings render through `<%= %>`, `link_to`, `mail_to` and `safe_join`. New-tab links carry `rel="noopener noreferrer"` and sr-only text.
- Publishing: `with_lock` re-reads the status, and `update!` plus `AuditLog.record!` share one transaction. A repeated action is a no-op with no audit row, which the request specs assert for all three record types.
- Media guard: a count check before `destroy!`, plus an `InvalidForeignKey` rescue. The RESTRICT FK rolls back, so `ActiveStorage`'s commit-time purge never runs.
- Performance: the pages index counts in one grouped query, and the public layout runs one links query plus one settings query, with a spec asserting a flat count.
- F-24 re-review: refusals confirmed for `<img>`, `<IMG>`, `<image>` and `<picture><source><img>`. Non-refused vectors (`<svg><image>`, `style` backgrounds) render no image after sanitization.

## Findings

- F-24 [P3] closed (repair re-reviewed and confirmed)
- F-25 [P3] open: every section stores an empty Action Text row, even kinds without a body (`app/models/page_section.rb:96`)
- F-18 to F-23 are out of scope for this review and were left unchanged.

## Remaining risk

- Check was not required and was not run. No manual browser walk of the admin or public screens was done beyond the passing system specs.
- `PublishesContent` and `MovesContent` do not lock against concurrent position swaps. Simultaneous moves can produce equal positions; `Positionable` documents this, and ordering then falls back to creation time.
- The image select on the section form loads every media asset without pagination. That is fine at current scale; it is unverified for a large library.
- Brakeman and bundler-audit advisories were not refreshed from the network (no fetch). `bin/bundler-audit` and `bin/importmap audit` were not run.

## Try it now

1. Run `bin/rails db:migrate`, `bin/rails db:seed`, then `bin/dev`. Sign in at http://localhost:3000/login as `admin@example.test` / `development-only-password` and enter the emailed code from `tmp/mails/`.
2. The sidebar shows **Pages**, **Navigation**, **Media** and **Settings**. Open **Pages**: you see the seven pages, Home to Terms and Conditions, each a Draft with "0 sections".
3. Click **Home**. Under **Add section**, click **Process steps**. Enter the heading "How we work", give Item 1 the title "Discover" and Item 2 the title "Build", then click **Add section**. It appears in the list as a Draft.
4. Add an **Introduction** section, then click **Move up** on it. It moves above Process steps. Click **Publish** on it: its badge changes to Published.
5. Add a **Call to action** section with the button link `javascript:alert(1)`. You see "Cta url must be a path like /services or an https:// address" and nothing is saved.
6. Open **Navigation** and click **Add header link**. Enter the label `Services` and link `/services`, add it, then click **Publish** on it.
7. Open http://localhost:3000. The header shows **Services**. The footer shows the contact details and social links you entered in **Settings**.
8. Back in **Navigation**, click **Move to drafts** on Services and reload the home page. The link is gone.
9. Sign in as `staff@example.test`. Pages, Navigation and Media aren't in the sidebar, and http://localhost:3000/admin/pages shows the access-denied page.
