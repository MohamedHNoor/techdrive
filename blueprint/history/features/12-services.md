# Feature: Services

**From build-plan:** feature 12
**Build attempt:** 1
**Status:** verified
**Branch:** feature/services
**Fixes:** F-22 (folded in: the shared image upload handling this feature extracts is where it lives)

## Goal

Content managers keep the agency's services in the admin: name, slug, summary,
rich-text description, one image with alt text, SEO title and description,
display order and draft/published state. Visitors see the published services at
`/services`, in order, and each one at `/services/<slug>` (PRD §4.3, P2-08). The
seven PRD services exist from the start as empty drafts.

## In scope

- `services` table, `Service` model and the seven seeded drafts.
- A shared `PublicImage` model concern extracted from `MediaAsset`, so services
  (and portfolio in feature 13) validate uploads the same way. It refuses a
  string attachable with the normal type error instead of raising (F-22).
- Admin: `/admin/services` list in display order with status badges, add, edit,
  delete, publish / move to drafts, move up / down. Sidebar entry "Services".
- Publishing a service that is not ready shows why instead of failing.
- Public: `/services` index and `/services/:slug` detail for published services
  only, with the service's SEO title and description in `<head>`.
- Docs: `docs/database-schema.md` services table matches what is built.

## Out of scope

- The shared SEO helper, canonical URLs, Open Graph, sitemap, draft preview
  (P2-18, feature 15). This feature only sets `<title>` and `<meta name="description">`.
- Image variants, `<picture>`, responsive sizes (P2-19, feature 15). Images
  render at their stored size, constrained by CSS, with `loading="lazy"` on the index.
- Homepage service highlights (P2-12, feature 15).
- The enquiry form's service select and `leads.service_id` (feature 16). A later
  feature adds any delete guard that leads need.
- Header links to `/services`: content managers add them in Navigation (feature 11).
- Other open findings (F-18 to F-21, F-23, F-25).

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`: build
all steps, running each step's focused specs, then run the full suite once and
present one review packet. Independent review is selected under
`when-sensitive` (migration, untrusted file uploads, public routes), and runs
automatically in a fresh subagent after an approved checkpoint commit.
`/complete` makes the work commit.

## Build steps

- [x] **1. Shared public image validation (F-22).** Move `MediaAsset`'s upload
  checks into `app/models/concerns/public_image.rb`:
  `public_image :file, required: true` declares `has_one_attached name,
  service: :local_public` and validates presence (when required), allowed type
  from the bytes (`CONTENT_TYPES` png/jpeg/webp/gif) and size (`MAX_FILE_SIZE`
  10 MB) with today's messages. Keep `MediaAsset::CONTENT_TYPES` reachable for
  the existing form. A string assigned to the attachment (a signed id, forged
  or real) is not attached and yields "must be a PNG, JPEG, WebP or GIF image";
  nothing raises. `MediaAsset` uses the concern with no behaviour change.
  **Done when:** `spec/models/media_asset_spec.rb` and
  `spec/requests/admin/media_assets_spec.rb` pass unchanged, a new request
  example posting `file: "garbage"` to create and to update answers 422 with
  that error and stores nothing, and a concern spec covers the string refusal.
  F-22 is marked `fixed`.

- [x] **2. Services table, model and seeded drafts.** Write the migration file
  complete in one go (never a generated empty stub: development auto-applies
  migrations). Create `services` per Data / contracts, inserting the seven PRD
  drafts in the same migration with SQL (no model reference). `Service`
  includes `Publishable`, `Sluggable` (`from: :name`), `Positionable` (no
  scope), `PublicImage` (`:image`, optional) and `CmsRichText`
  (`:description`). Add `Service.seed_defaults!` (inserts the seven only when
  no service exists) and call it from `db/seeds.rb`. Add a `:service` factory.
  **Done when:** model specs cover the validations, the publish-readiness rule,
  alt text clearing on image removal, slug generation and ordering;
  `bin/rails db:migrate` then `db:rollback` then `db:migrate` succeed in
  development; the development database holds the seven drafts.

- [x] **3. Admin services screens.** Routes:
  `resources :services, only: %i[ index new create edit update destroy ]` under
  `admin`, with `scope module: :services { resource :publication, only:
  %i[ create destroy ]; resource :position, only: :update }`.
  `Admin::ServicesController` uses `ManagesContent`; publication and position
  controllers use `PublishesContent` / `MovesContent` like navigation links.
  List (ordered): thumbnail or "No image", name, `/services/<slug>`, status
  badge, Edit, Publish / Move to drafts, Move up / Move down (hidden at the
  edges), Delete with confirm "Delete this service? Its image is deleted too.".
  Empty state "No services yet." with an "Add service" button. Form: name,
  slug (optional on create, hint that blank uses the name; on edit, hint that
  changing it changes the page address), summary, description (rich text),
  image (file field with `accept` from `PublicImage::CONTENT_TYPES`), image alt
  text, "Remove image" checkbox when one is stored, SEO title, SEO description.
  A failed save re-renders with the error summary and shows the stored image,
  not the refused one (the media library's `@stored_file` pattern). In
  `PublishesContent`, rescue `ActiveRecord::RecordInvalid` from the status
  change: redirect back with alert "Can't publish yet: <full messages>." and no
  audit row. Sidebar "Services" (new `briefcase` icon in `IconHelper`), between
  Pages and Navigation, shown with `manages_content`.
  **Done when:** request specs cover index/new/create/edit/update/destroy,
  publish and unpublish (audited `content.published` / `content.unpublished`
  with `type: "Service"`), publish refused for a seeded empty draft (alert, no
  audit, still draft), move up/down and an unknown direction (422), staff
  without `can_manage_content` getting 403 on every action, and a forged image
  string answering 422. The route walk spec passes with the new routes.

- [x] **4. Public services pages.** In the `public` scope:
  `resources :services, only: %i[ index show ], param: :slug`.
  `Public::ServicesController` loads only `Service.published`:
  index ordered with `with_attached_image`; show by slug, so a draft or unknown
  slug is a 404. Index: heading "Services", a card per service (image with its
  alt text and `loading="lazy"` when present, name, summary, link to the
  detail page). With none published: "Our services will be listed here soon."
  Detail: name as `<h1>`, image when present, description rendered through
  Action Text (sanitized) in `.rich-text`, a "Start a project" link to
  `/contact`, and "All services" back to `/services`. `<title>` is
  `seo_title` or "<name> · Nodeva Digital"; `<meta name="description">` is
  `seo_description` or the summary (index: "Services · Nodeva Digital" and
  the site's `default_seo_description` when set).
  **Done when:** request specs show the published services in order and not
  drafts, the empty state, the detail page with title and meta description
  (both fallbacks), 404 for a draft and an unknown slug, and that hostile
  description markup renders sanitized.

- [x] **5. Browser journey and docs.** System spec: an admin adds a service with
  an image and description, publishes it, and the public `/services` and
  detail page show it; at 375 px wide the index and detail have no horizontal
  scroll. Update `docs/database-schema.md` services (summary default `''`,
  publish rule, image alt rule, index) and the authorization doc's CMS
  route list if it lists screens.
  **Done when:** `bundle exec rspec spec/system/services_spec.rb` passes, then
  the full suite, `bin/rubocop` and `bin/brakeman --no-pager` pass.

## Files / areas

- `app/models/concerns/public_image.rb` (new), `app/models/media_asset.rb`
- `db/migrate/<timestamp>_create_services.rb`, `db/schema.rb`, `db/seeds.rb`
- `app/models/service.rb`
- `config/routes.rb`
- `app/controllers/admin/services_controller.rb`,
  `app/controllers/admin/services/{publications,positions}_controller.rb`,
  `app/controllers/concerns/publishes_content.rb`
- `app/views/admin/services/{index,new,edit,_form}.html.erb`
- `app/views/layouts/admin.html.erb`, `app/helpers/icon_helper.rb`
- `app/controllers/public/services_controller.rb`,
  `app/views/public/services/{index,show}.html.erb`
- `spec/models/service_spec.rb`, `spec/models/concerns/public_image_spec.rb`,
  `spec/requests/admin/services_spec.rb`, `spec/requests/public/services_spec.rb`,
  `spec/requests/admin/media_assets_spec.rb`, `spec/system/services_spec.rb`,
  `spec/factories/services.rb`
- `docs/database-schema.md`

## Data / contracts

**`services` table** (UUID key, timestamps):

| Column | Type | Rules |
|---|---|---|
| name | string, not null | present, at most 80 |
| slug | string, not null | unique index; `Sluggable` format, at most 100 |
| summary | string, not null, default `''` | stripped; at most 200; required to publish |
| image_alt | string | stripped, blank becomes NULL; at most 250; required when an image is stored; cleared when the image is removed |
| position | integer, not null | `Positionable`, no scope |
| status | string, not null, default `draft` | check `draft`/`published` |
| published_at | timestamptz | `Publishable` |
| seo_title | string | at most 70 |
| seo_description | string | at most 160 |

Index on `(status, position)` for the public list.
`has_rich_text :description` via `cms_rich_text :description` (no column; no
attachments or `<img>`; required to publish). `has_one_attached :image` on
`local_public` via `PublicImage`; deleting a service purges its image.

**Publish rule:** a published service must have a summary and a description.
Drafts may have neither, so the seeded rows are valid. Validation runs on every
save, so a published service cannot be emptied either.

**Seeded drafts** (positions 1-7, summary `''`, no description):
Business websites (`business-websites`), Custom web applications
(`custom-web-applications`), SaaS development (`saas-development`),
E-commerce development (`e-commerce-development`), Client portals and dashboards
(`client-portals-and-dashboards`), API integrations (`api-integrations`),
Website maintenance and support (`website-maintenance-and-support`).

**Routes:** `GET /services`, `GET /services/:slug` (public);
`/admin/services` (index, new, create, edit, update, destroy),
`POST|DELETE /admin/services/:service_id/publication`,
`PATCH /admin/services/:service_id/position` with `direction=up|down`.

**Permitted params:** `service: name slug summary description image image_alt
remove_image seo_title seo_description`. A blank `image` on update keeps the
stored one. `remove_image` with no new file detaches the image.

**Audit:** only publication changes, as `content.published` /
`content.unpublished` with metadata `{ type: "Service" }` (existing concern).

## Testing

- Model: `spec/models/service_spec.rb`, `spec/models/concerns/public_image_spec.rb`.
- Requests: admin services (including authorization and the forged image),
  media assets garbage-string examples, public services.
- System: `spec/system/services_spec.rb` with an image fixture already used by
  the media library specs.
- Final gate: `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`.
  At the start of this spec, `main` (`70e8aa3`) has the same tree as the
  feature 11 work commit, which passed 758 examples, RuboCop and Brakeman; the
  suite was not rerun for this spec.

## Notes for the AI

- Write each migration file complete before saving; delete nothing by hand.
- Admin screens follow `admin/navigation_links` (list, publication and
  position controllers) and `admin/media_assets` (image form, stored image on
  a failed save). Keep user text escaped; rich text goes only through Action
  Text's renderer.
- Public controllers inherit `Public::BaseController` and need no policy; the
  `published` scope is the boundary.
- `Service` is the model name; `app/services/` (service objects) is unrelated.
- Render image URLs with `url_for(service.image)` as the media library does.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":12386,"specSha256":"6be4fbc352271e563f8a0cf3f2dc6049edeb13053b5497b7931f034cee76e402","branch":"refs/heads/feature/services","head":"f3ed1c931d2027723d3070b04989026821b64534","baseRef":"refs/heads/main","baseCommit":"70e8aa3e951943e726b543e75a8f5e50cd5008b0","sourceTree":"2e52d3d941297edebcda90969516921ef62fd032","landing":"local-merge","absentOptional":[]} -->

## Findings

No finding was resolved by this feature. Still open in the ledger at completion:

- F-22 [P3] open: re-reviewed after this feature's partial repair; a whitespace-only string still raises `InvalidSignature` on media and service create, and `remove_image` clears a string refusal
- F-26 [P3] open: `docs/authorization.md` CMS screen and audit lists omit services

## Independent review

**Status:** passed
**Target commit:** f3ed1c931d2027723d3070b04989026821b64534
**Base commit:** 70e8aa3e951943e726b543e75a8f5e50cd5008b0
**Base ref:** main
**Spec hash:** 6be4fbc352271e563f8a0cf3f2dc6049edeb13053b5497b7931f034cee76e402
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-27T06:18:49Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-27T06:24:34Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `70e8aa3e951943e726b543e75a8f5e50cd5008b0..f3ed1c931d2027723d3070b04989026821b64534` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `git rev-parse HEAD` / `git merge-base main HEAD` / `shasum -a 256 blueprint/context/current-feature.md`: pass (HEAD, merge base and spec hash match the request; only review.md differed from the target)
- `bundle exec rspec` (first run): fail (12 system examples across 6 unrelated system files failed intermittently)
- `bundle exec rspec spec/system`: pass (46 examples, 0 failures)
- `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"`: pass (789 examples, 0 failures)
- `bundle exec rspec` (second run): pass (835 examples, 0 failures)
- `bin/rubocop`: pass (225 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 warnings)
- Scratch request probe outside the repo (/private/tmp scratchpad): ran; confirmed the F-22 residual cases

## Evidence

- Reviewed the full 70e8aa3..f3ed1c9 delta: PublicImage concern and MediaAsset refactor, Service model, migration, schema, seeds, admin services/publications/positions controllers, PublishesContent rescue, routes, admin and public views, sidebar, icon, docs/database-schema.md, and all new or changed specs.
- Authorization: every admin services action authorizes through ManagesContent (Admin::ContentPolicy) before lookup and loads through the policy scope; public controller reads only Service.published, so drafts and unknown slugs are 404.
- Output safety: names, summaries and slugs are ERB-escaped; description renders only through Action Text's sanitizer; CmsRichText refuses attachments and img; migration seed SQL uses connection.quote with constant values.
- Uploads: type is identified from the bytes, size is capped at 10 MB, files are stored on local_public; non-blank strings are refused, but a whitespace-only string still raises on create (F-22 kept open).
- Performance: admin and public lists use with_attached_image and ordered; the spec asserts a constant query count for the admin list; index on (status, position) backs the public list.
- Tests: model, request (including 403 for staff without the permission, publish refused for an empty seeded draft, forged image strings, hostile markup) and a system journey at 375 px; no skipped or focused examples found in the delta.

## Findings

- F-22 [P3] re-reviewed and moved from fixed back to open: whitespace-only string still raises InvalidSignature on create; remove_image clears a string refusal
- F-26 [P3] open: docs/authorization.md CMS screen and audit lists omit services

## Remaining risk

- The first full `bundle exec rspec` run had 12 intermittent system-spec failures in unrelated files; isolated system and full reruns passed, so the cause (likely browser timing or local load) was not identified.
- Check was not required and was not run; the running app was not exercised beyond the system specs.
- `bin/bundler-audit` and `bin/importmap audit` were not run (network-backed); no dependency changes are in the delta.

## Try it now

1. Run `bin/rails db:migrate`, then `bin/dev`. Sign in at http://localhost:3000/login as `admin@example.test` / `development-only-password` and enter the emailed code from `tmp/mails/`.
2. Click **Services** in the sidebar. You see the seven services, Business websites to Website maintenance and support, each a Draft with "No image".
3. Click **Publish** on Business websites. You see "Can't publish yet: Summary can't be blank on a published service and Description can't be blank on a published service." and it stays a Draft.
4. Click **Edit** on Business websites. Enter a summary, type a description, choose a PNG image, enter alt text and click **Save service**. The list shows the thumbnail.
5. Click **Publish** on it, then **Move down**. It moves below Custom web applications.
6. Open http://localhost:3000/services. You see one card with the image, name and summary. Click **Read more**: the detail page shows the description, and the browser tab shows "Business websites · Nodeva Digital".
7. Open http://localhost:3000/services/saas-development. It's a draft, so you get a 404.
8. Sign in as `staff@example.test`. Services isn't in the sidebar, and http://localhost:3000/admin/services shows the access-denied page.
