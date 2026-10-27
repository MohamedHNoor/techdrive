# Feature: CMS foundation

**From build-plan:** feature 10
**Build attempt:** 1
**Status:** verified
**Branch:** feature/cms-foundation

## Goal

Lay the foundation every Phase 2 content feature builds on (P2-01 to P2-05):

- Active Storage with UUID keys and a public storage service
- Action Text rich text (ADR-026, accepted 2026-10-27), with in-text uploads turned off
- shared `Publishable`, `Sluggable`, `Positionable` and `CmsRichText` model concerns
- the agency `SiteSetting` singleton with an administrator settings form
- a media library of images with alt-text rules, gated by `can_manage_content`

## In scope

- **Storage:**
  - `active_storage:install` and `action_text:install` with UUID primary and foreign keys
  - a `local_public` Disk service (`public: true`)
  - the unauthenticated direct-upload endpoint closed
- **Rich text:**
  - Trix loaded only on pages that show an editor
  - the heading button produces `<h2>`
  - file tools hidden and file drops refused in the editor
  - attachments refused by validation
  - toolbar and content styled for `nodeva-light` and `nodeva-dark`
  - a `rich_text_area` field in `NodevaFormBuilder`, shown in the styleguide
- **Concerns:** `Publishable` (draft/published), `Sluggable` (generated, unique, editable slugs), `Positionable` (append and move within a scope) and `CmsRichText` (`has_rich_text` without attachments).
- **Site settings:**
  - the `site_settings` table with P2 columns only, and `SiteSetting.instance`
  - `/admin/settings` for the administrator only
  - a `settings.changed` audit row listing the changed keys
- **Media library:**
  - the `media_assets` table and model on the public service, images only
  - `/admin/media_assets` index, new, create, edit, update and destroy, gated by `Admin::ContentPolicy` (`can_manage_content`; the administrator has every flag implicitly)
- **Navigation:** sidebar entries "Media" (`folder` icon, content permission) and "Settings" (`cog` icon, administrator).
- **Seeds:** `SiteSetting.instance` is created.

## Out of scope

- Pages, sections, navigation links, services, portfolio, testimonials and FAQs (features 11 to 14). This feature ships the concerns they use, not their tables.
- Draft preview (`?preview=1`) and public rendering of any content (features 11 to 15).
- `content.published` / `content.unpublished` audit rows. They need an actor and a real content screen, so they come with feature 11.
- Image variants and responsive sizes (P2-19, feature 15). The library shows originals scaled with CSS. libvips is not guaranteed on CI.
- Billing settings columns (P6, feature 35) and production object storage (OD-04, feature 46).
- Pagination of the media library (ADR-020 arrives in feature 18).
- Preventing deletion of an image that content uses. There are no references yet; the foreign keys from feature 11 onwards will `RESTRICT` it.

## Build loop

`workflow.stepReview` is `feature` and checkpoint commits are disabled. Build every step in order with its focused specs, then run the full suite, RuboCop and Brakeman once, and present one review packet. This adds file uploads, a new public storage service, administrator settings, permission-gated screens and migrations, so the independent review gate (`when-sensitive`) applies before `/complete`.

## Build steps

- [x] **1. Active Storage, Action Text and storage services.**
  - Run `bin/rails active_storage:install` and `bin/rails action_text:install`. Check that the generated migrations use `uuid` for `id`, `record_id` and `blob_id`; the generator reads `config/initializers/generators.rb`. Fix them if not, then `bin/rails db:migrate`.
  - `config/storage.yml`: add `local_public` (Disk, `public: true`). Its root is `storage/public` (already ignored by `/storage/*`), or `tmp/storage/public` in test.
  - Close direct uploads: an initializer's `config.to_prepare` adds `before_action { head :not_found }` to `ActiveStorage::DirectUploadsController`. Nothing in the app uses direct uploads; the media library posts the file in its form.
  - Undo the installer's site-wide JavaScript:
    - remove `import "trix"` / `import "@rails/actiontext"` from `app/javascript/application.js`
    - pin `trix` with `preload: false`; `@rails/actiontext` is not pinned, because it only handles uploads, which are off
  - Keep the installer's CSS and the `layouts/action_text/contents/_content.html.erb` wrapper. Give the wrapper the class `rich-text`.
  - **Done when** specs show:
    - `db/schema.rb` has the three Active Storage tables and `action_text_rich_texts` with uuid keys.
    - `ActiveStorage::Blob.services.fetch(:local_public).public?` is true.
    - `POST /rails/active_storage/direct_uploads` answers 404 for a signed-out visitor and for a signed-in administrator, and creates no blob.
    - The public home page HTML has no `modulepreload` or import of `trix`.

- [x] **2. Shared content concerns.** In `app/models/concerns/`:
  - **`Publishable`:**
    - `STATUSES = %w[ draft published ]`, with an inclusion validation; the column default is `draft`
    - scopes `published` and `drafts`; predicates `published?` and `draft?`; `publish!` and `unpublish!`
    - when the model has a `published_at` column, it is set to `Time.current` on the change to published and cleared on the change to draft, so `published_at` is present exactly when published
  - **`Sluggable`:**
    - `sluggable from: :title`
    - the slug is normalized (stripped, lower case) and must match `\A[a-z0-9]+(?:-[a-z0-9]+)*\z`, at most 100 characters, unique (validation, and each table's unique index)
    - on create with a blank slug, it is generated with `parameterize` from the source, cut at a hyphen to 100 characters, with `-2`, `-3`, … appended until unused
    - a source that yields nothing (for example `"!!!"`) leaves the slug blank, so "can't be blank" shows
    - an entered duplicate is an error, not renamed
  - **`Positionable`:**
    - `positionable scope: :page_id` (the scope is optional)
    - on create, a blank `position` becomes the highest position in the scope plus 1 (or 1)
    - `ordered` sorts by `position`, then `created_at`
    - `move_higher!` / `move_lower!` swap positions with the neighbour in the same scope inside one transaction; at an edge they do nothing
  - **`CmsRichText`:**
    - `cms_rich_text :body, required: false` calls `has_rich_text`
    - adds the error "can't contain files or images" on that field when the content has any attachment
    - with `required: true`, also validates presence
  - **Done when** model specs on a test-only table, created in `before(:all)` and dropped in `after(:all)`, cover:
    - **Publishable:** each transition and `published_at`; a model without `published_at`
    - **Sluggable:** generation, collision suffixes, the 100-character cut, an empty source, an entered duplicate refused, normalization, the format
    - **Positionable:** appending within and across scopes; moving at the edges and in the middle
    - **CmsRichText:** an attachment refused; required presence; XSS payloads sanitized when rendered (`<script>`, `<img onerror>`, a `javascript:` link, `<iframe>`, `style` attributes)

- [x] **3. Rich text editor.**
  - `NodevaFormBuilder#rich_text_area` wraps Rails' helper through the same `field` path: a label, hint, errors and `aria-describedby`.
  - `rich_text_controller.js`, a Stimulus controller on the editor. On connect it imports `trix`, then, before Trix defines its elements on the next tick:
    - sets `Trix.config.blockAttributes.heading1.tagName = "h2"`
    - cancels `trix-file-accept` and removes any `trix-attachment-add` attachment
  - CSS hides the file tools button group.
  - CSS in `app/assets/tailwind/application.css`:
    - the Trix toolbar, buttons and editor use daisyUI theme tokens in both themes, with a visible focus ring and buttons of at least 44 px
    - `.rich-text` styles h2, paragraphs, lists, links, quotes and code
  - The styleguide "Forms" section shows a rich text field.
  - **Done when:**
    - A form builder spec shows the label, hint and error wiring.
    - A system spec on the styleguide shows: the editor loads; the heading button gives `<h2>` in the hidden input; the attach-files button is not visible; and the toolbar works in both themes, with no console errors.

- [x] **4. Site settings.**
  - **Migration** `create_site_settings`, with the P2 columns from `docs/database-schema.md`:
    - `singleton boolean NOT NULL DEFAULT true`, with a unique index and a check `singleton = true`
    - `agency_name NOT NULL`
    - `social_links jsonb NOT NULL DEFAULT '[]'`
    - `time_zone NOT NULL DEFAULT 'Pacific/Auckland'`
    - the remaining contact, footer and SEO columns, nullable
  - **`SiteSetting.instance`** returns the one row, creating it with `agency_name: "Nodeva Digital"`. It retries the lookup on `ActiveRecord::RecordNotUnique`.
  - **Validations:**
    - `agency_name` is present
    - strings are at most 255 characters; `address` and `footer_text` at most 2,000
    - `contact_email` has an email format and is normalized to lower case
    - `time_zone` uses the same inclusion as `User`
    - `social_links` is an array of `{ "network", "url" }`; `network` is in `SOCIAL_NETWORKS = %w[ linkedin facebook instagram x youtube github ]`, used at most once; `url` is `https://` with a host
  - **The form** has one optional URL field per network, in that order; a blank field is dropped. The model keeps `social_links` in network order.
  - **Routes:** `namespace :admin { resource :settings, only: %i[ show update ] }`.
  - **`Admin::SettingsController`:**
    - authorizes with the headless `Admin::SettingsPolicy` (`show?`/`update?` = `user.admin?`)
    - `params.expect(site_setting: [ ...fields, *SOCIAL_FIELDS ])`, where `SOCIAL_FIELDS` are the per-network virtual attributes `social_link_<network>` that rebuild `social_links`
    - on success, redirects to `/admin/settings` with "Settings saved."; on failure, renders 422 with the error summary and inline errors
  - **Audit:** when anything changed, a `settings.changed` row with the actor `Current.user`, auditable the setting, and `{ changed: [keys] }` (column names only, never values).
  - **Seeds:** call `SiteSetting.instance`.
  - **Done when** model and request specs show:
    - one row only, including when the second insert is refused
    - each validation
    - the administrator saves, and the audit row lists only the changed keys
    - a no-change save writes no audit row
    - staff (even with every flag) get the standard denial
    - signed-out visitors are sent to sign in
    - the route walk passes

- [x] **5. Media library.**
  - **Migration** `create_media_assets`:
    - `title NOT NULL`, `alt_text`, `decorative boolean NOT NULL DEFAULT false`
    - `uploaded_by_id uuid` FK to users, `ON DELETE RESTRICT` (nullable)
    - index on `created_at`
  - **`MediaAsset`:**
    - `has_one_attached :file, service: :local_public`
    - `belongs_to :uploaded_by, class_name: "User", optional: true`
  - **Validations:**
    - title present, at most 255 characters
    - file attached
    - content type in `image/png image/jpeg image/webp image/gif`. A new upload is identified from its first bytes with Marcel, because Active Storage falls back to the filename and the browser's type when the bytes are unrecognized. Only an uploaded file is accepted: a blob or signed id is refused. SVG is refused
    - at most 10 MB
    - `alt_text` required unless `decorative`, at most 250 characters
    - a decorative image saves with `alt_text` nil
  - **`Admin::ContentPolicy`**, used through `policy_class:` / `policy_scope_class:` for every CMS record:
    - `index?`, `create?`, `update?`, `destroy?` = `user.staff_can?(:manage_content)`
    - `Scope` resolves all or none
  - **`Admin::MediaAssetsController`:**
    - `index` lists the images newest first, through the policy scope, as a card grid. Each card shows the image (`alt` is the alt text, or `""` when decorative), the title, a "Decorative" badge when set, and Edit and Delete. The empty state is "No images yet" with an Upload button.
    - `new` / `create`: title, file (`accept` limited to the four types), alt text with the hint "Describe the image for people who can't see it.", and a decorative toggle. `uploaded_by` is `Current.user`.
    - `edit` / `update`: the same form, with an optional replacement file. A failed replacement keeps and shows the stored image.
    - `destroy` uses `turbo_confirm` ("Delete this image? Pages using it will lose it.") and purges the file.
    - Records are found only through the policy scope. Success redirects to the index with "Image uploaded." / "Image updated." / "Image deleted."; failure is 422 with errors.
  - Add `file_field` to `NodevaFormBuilder` (base class `file-input`).
  - **Done when** model, request and system specs show:
    - each validation, including a text file renamed `.png`, an SVG and an oversized file (size stubbed)
    - a staff user with `can_manage_content` and the administrator can upload, edit, replace and delete
    - staff without the flag get the standard denial on every action
    - an unknown id gives 404
    - signed-out visitors are sent to sign in
    - the index query count is flat as images grow (`with_attached_file`)
    - a system spec uploads an image and sees it in the grid at 375 px and at desktop width

- [x] **6. Navigation and final gate.**
  - Admin sidebar: "Media" when `policy([ :admin, :content ]).index?` allows it, and "Settings" when `policy([ :admin, :settings ]).show?` does. The current item is highlighted.
  - Update `docs/authorization.md`:
    - §3.1 "CMS content" names `Admin::ContentPolicy`
    - "Agency settings" names `Admin::SettingsPolicy`
    - note that direct uploads are closed
  - **Done when:**
    - A request spec shows the administrator sees both entries, staff with the content flag see only "Media", and staff without it see neither.
    - The full gate is green: `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`.

## Files / areas

- **Install:**
  - `db/migrate/*_create_active_storage_tables.active_storage.rb`, `*_create_action_text_tables.action_text.rb`, `db/schema.rb`
  - `config/storage.yml`, `config/importmap.rb`
  - `config/initializers/active_storage.rb` (direct uploads closed)
  - `app/views/layouts/action_text/contents/_content.html.erb`, `app/views/active_storage/blobs/_blob.html.erb` (installer)
  - the installer's CSS
- **Concerns:** `app/models/concerns/{publishable,sluggable,positionable,cms_rich_text}.rb`
- **Editor:**
  - `app/form_builders/nodeva_form_builder.rb`
  - `app/javascript/controllers/rich_text_controller.js`, `app/javascript/application.js`
  - `app/assets/tailwind/application.css`
  - `app/views/admin/styleguides/show.html.erb`
- **Settings:**
  - `db/migrate/*_create_site_settings.rb`, `app/models/site_setting.rb`
  - `app/policies/admin/settings_policy.rb`, `app/controllers/admin/settings_controller.rb`, `app/views/admin/settings/show.html.erb`
- **Media:**
  - `db/migrate/*_create_media_assets.rb`, `app/models/media_asset.rb`
  - `app/policies/admin/content_policy.rb`, `app/controllers/admin/media_assets_controller.rb`, `app/views/admin/media_assets/{index,new,edit,_form}.html.erb`
- **Shared:** `config/routes.rb`, `app/views/layouts/admin.html.erb`, `db/seeds.rb`, `docs/authorization.md`
- **Specs:**
  - `spec/models/concerns/*_spec.rb`, `spec/models/site_setting_spec.rb`, `spec/models/media_asset_spec.rb`
  - `spec/requests/admin/settings_spec.rb`, `spec/requests/admin/media_assets_spec.rb`, `spec/requests/active_storage_spec.rb`
  - `spec/form_builders/nodeva_form_builder_spec.rb`
  - `spec/system/rich_text_spec.rb`, `spec/system/media_library_spec.rb`
  - `spec/factories/{site_settings,media_assets}.rb`, small image fixtures in `spec/fixtures/files/`

## Data / contracts

- **Keys:** every new table uses a `uuid` primary key and real foreign keys (`RESTRICT`), following `docs/database-schema.md`.
- **Rich text:**
  - stored in `action_text_rich_texts` (`record_type`, `record_id uuid`, `name`, `body`), with no column on the owning table
  - rendered only through Action Text, which sanitizes on every render
  - `CmsRichText` fields hold no attachments
- **`site_settings`:**
  - P2 columns only, one row (`singleton` unique and `= true`)
  - `social_links` is `[{"network":"linkedin","url":"https://..."}]` in `SOCIAL_NETWORKS` order
  - the audit metadata holds column names only
- **`media_assets`:**
  - `title`, `alt_text` (nil when decorative), `decorative`, `uploaded_by_id`
  - the file on the `local_public` service
  - allowed types `image/png`, `image/jpeg`, `image/webp`, `image/gif`, at most 10 MB, no SVG
- **Storage:** blobs on `local_public` get permanent unsigned URLs, by design for public site images. Private files keep the default `local` service. The direct-upload route answers 404.
- **Authorization:**

| Resource | Administrator | Staff |
|---|---|---|
| Media library (all actions) | yes | `can_manage_content` |
| `/admin/settings` | yes | no |

  Denials use the existing standard denial (`Pundit::NotAuthorizedError` handling).
- **Routes:**

| Verb | Path | Action |
|---|---|---|
| GET, PATCH | `/admin/settings` | settings form, save |
| GET | `/admin/media_assets` | library |
| GET, POST | `/admin/media_assets/new`, `/admin/media_assets` | upload |
| GET, PATCH | `/admin/media_assets/:id/edit`, `/admin/media_assets/:id` | edit |
| DELETE | `/admin/media_assets/:id` | delete |

## Testing

- **Model:** the four concerns on a test-only table, `SiteSetting`, `MediaAsset`.
- **Request:**
  - settings and media library permissions for every actor
  - validation paths and the audit row
  - direct uploads closed
  - no Trix preload on public pages
  - 404 for unknown ids
  - sidebar entries
- **N+1:** a query-count spec on the media library index.
- **System:** the rich text editor in the styleguide (h2, no file tools, both themes); uploading an image at phone and desktop widths.
- **Security:** XSS payloads through `CmsRichText`; a fake image and SVG refused; the route walk covers the new `/admin` routes automatically.

## Notes for the AI

- **Decision record:** ADR-026 was changed to Action Text on 2026-10-27 at the product owner's request. `docs/decisions.md`, both project plans, `docs/database-schema.md`, `docs/architecture.md` and the overview were already updated on this branch before this spec; they belong to this feature's commit.
- **Choices to confirm in review (reversible, no stored data yet):**
  - the social network list `linkedin facebook instagram x youtube github`
  - image types PNG, JPEG, WebP and GIF, with a 10 MB limit
  - slugs at most 100 characters
- **Escaping:** titles, alt text, uploader names and settings values render only through `<%= %>`. Rich text renders only through Action Text, never `html_safe` or `raw`.
- **Trix CSP:** `style-src` already allows inline styles, which Trix's injected `<style>` needs. Check the system spec's console for CSP errors.
- **Trix labels:** `trix-editor` takes its accessible name from `<label for>`. Check that the builder's label targets the editor id.
- **Content type:** identify a new upload from its bytes (`Marcel::MimeType.for(io)` without a name). Don't trust the filename, the browser's type or Active Storage's fallback to them.
- **Testing a failed replacement:** with Rails 8.1 the new attachment is not stored until save. Show the stored image from `file.attachment_change`'s old value or a reload, never the unsaved blob's URL.
- **Rate limits:** none are added. Uploads already require an authorized staff session.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":19666,"specSha256":"fd7b15f3f0c9eaecee3f33b021ef927807deff01eab6e3b772fc2f5b9b44ba03","branch":"refs/heads/feature/cms-foundation","head":"b8e64b737f1ad3b9323a31c212eeb78658bdca4c","baseRef":"refs/heads/main","baseCommit":"b106f821f902f73f3b6b0fff4b30023dd7c82440","sourceTree":"0bafa92209009816c07c1960ac79aa75872f5559","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** b8e64b737f1ad3b9323a31c212eeb78658bdca4c
**Base commit:** b106f821f902f73f3b6b0fff4b30023dd7c82440
**Base ref:** main
**Spec hash:** fd7b15f3f0c9eaecee3f33b021ef927807deff01eab6e3b772fc2f5b9b44ba03
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-10-27T05:36:37Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-10-27T05:40:06Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain --untracked-files=all`: pass (HEAD = target, merge base = base, spec hash matches, only review.md differed; spec is tracked)
- `bundle exec rspec`: pass (627 examples, 0 failures, including system specs)
- `bin/rubocop`: pass (184 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 warnings, 0 errors)
- Scratch request/model probes run with `bundle exec rspec` from outside the repo (deleted afterwards): forged `file` string, first settings save, raw `<img>` in CmsRichText

## Evidence

- Reviewed the full `b106f82..b8e64b7` delta against the active spec (feature 10, CMS foundation): migrations and schema (uuid keys, `RESTRICT` FK, singleton unique index and check), `config/storage.yml` `local_public`, the direct-upload 404 initializer, the Trix import-map pin (`preload: false`), the four concerns, `SiteSetting`, `MediaAsset` (Marcel byte sniffing, blob and signed-id refusal, 10 MB, alt-text rules), `Admin::ContentPolicy`/`SettingsPolicy`, both controllers, views, sidebar, form builder, Stimulus controller and specs.
- Unchanged callers checked: `Admin::BaseController` (require_staff, verify_authorized, verify_policy_scoped on index), `ApplicationPolicy` default deny, `User#staff_can?`/`admin?`. Users are never destroyed, so the `uploaded_by` `RESTRICT` FK cannot block a code path.
- Authorization: `authorize` runs before the record lookup; the lookup goes through the policy scope; staff without the flag get 403 on every action; settings are admin-only; signed-out visitors are redirected. All are covered by request specs.
- Escaping: titles, alt text, uploader names and settings render only through `<%= %>`, with no `html_safe` or `raw`. Rich text renders through Action Text's sanitizer, and XSS payload specs exist.
- Performance: the index uses `with_attached_file` and `preload(:uploaded_by)`, and the query-count spec is flat. The lack of pagination is out of scope per the spec (ADR-020, feature 18).
- Tests: no focused, skipped or pending examples in the new specs. Assertions check behaviour (status, persisted state, audit metadata, DOM), not implementation.

## Findings

- F-22 [P3] open: a forged `file` string raises an unhandled `InvalidSignature` (500) on media create/update
- F-23 [P3] open: the first settings save stores `""` and audits untouched fields as changed
- F-24 [P3] open: CmsRichText keeps raw `<img>` tags (hot-linked images bypass the media library); follow-up for feature 11
- No P0 or P1 findings. F-18 to F-21 come from earlier features and were not in this review's scope.

## Remaining risk

- `/check` was not run (not required by the request), so no live-browser walkthrough beyond the passing system specs.
- File drops into the editor (`trix-file-accept` / `trix-attachment-add` handlers) have no system spec. The model-level attachment refusal is the enforced guard.
- `Positionable` swaps positions without row locks. Concurrent reorders could leave equal positions, which sort by `created_at` as documented. Not exercised until feature 11.
- `SiteSetting.instance`'s `RecordNotUnique` retry is covered by a stub, not a real concurrent insert.

## Try it now

1. Run `bin/rails db:migrate`, `bin/rails db:seed`, then `bin/dev`. Sign in at http://localhost:3000/login as `admin@example.test` / `development-only-password` and enter the emailed code from `tmp/mails/`.
2. The sidebar now shows **Media** and **Settings**. Open **Settings**, fill in a tagline and a LinkedIn link starting with `https://`, and click **Save settings**. You see "Settings saved."
3. Enter `http://facebook.com` in the Facebook field and save. You see "Facebook must be an https:// address" and nothing is saved.
4. Open **Media** and click **Upload image**. Choose a PNG or JPEG, give it a title and alt text, and click **Upload image**. It appears in the grid with "Uploaded … by Avery Admin".
5. Click **Edit** on it, turn on **Decorative image** and save. The card shows a "Decorative" badge and no alt text.
6. Click **Delete** and confirm in the dialog. You see "Image deleted." and the "No images yet" empty state.
7. Open **Styleguide** and go to **Forms**. In **Project story**, click the heading button and type: the text appears as a large heading. There is no attach-files button.
8. Sign out and sign in as `staff@example.test`. Neither **Media** nor **Settings** appears, and http://localhost:3000/admin/settings shows the access-denied page.
