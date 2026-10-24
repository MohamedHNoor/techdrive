# Feature: App, auth and mailer layouts

**From build-plan:** feature 3b
**Build attempt:** 1
**Branch:** feature/app-auth-and-mailer-layouts
**Status:** verified

## Goal

Build the remaining P1-11 layouts:

- `auth`
- `admin` and `portal`, which share an app shell: a dark sidebar that stays in
  place on desktop and becomes a drawer from the left on mobile and tablet
- `mailer`, in HTML and text

Add a development-only preview page, so each layout can be seen before
authentication (feature 5) and the areas (feature 6) exist. Close the
cross-layout theme gap left by 3a. This completes P1-11 and build-plan item 3.

## Design reference

- **`prototypes/admin-dashboard.html` and `prototypes/portal-project.html`:**
  use the app shell only. That covers the sidebar, scrim, top bar (menu button,
  title, theme toggle) and main padding. The dashboard and portal content
  belong to later features.
- **`prototypes/theme.css`:** the sidebar chrome tokens, which stay dark in
  both themes.
- **`prototypes/base.css` lines 131–185:** app shell sizing.
  - Sidebar: 248px on desktop, `min(82%, 248px)` as a drawer.
  - Top bar: 60px.
  - Main padding: 16px, then 24px from `md`, then 32px from `lg`.
- **`docs/design-system.md`:** §6.2 auth, §6.3 admin, §6.4 portal, §6.5 mailer,
  and the §9 accessibility checklist.
- **Breakpoints:** mobile first, then tablet at 768px (`md`) and desktop at
  1024px (`lg`).
- **Prototypes cleanup:** `prototypes/` is fully used up after this feature, so
  `/complete` deletes it.

## In scope

- **Shared partials.**
  - Extract the 3a theme toggle into `layouts/shared/_theme_toggle` and use it
    in both the public layout and the app top bar.
  - Extract the skip link into `layouts/shared/_skip_link`.
- **`auth` layout** (`layouts/auth.html.erb`):
  - Defaults to `nodeva-light`; the `theme` cookie still wins.
  - A centred card on a `base-200` page, with the logo (linking home) at the
    top.
  - Includes the skip link, `main#main` and the flash region.
  - No navigation and no theme toggle. ADR-027 puts the toggle in the public
    header and the app top bar only.
- **App shell** (`layouts/shared/_app_shell`), used by `admin` and `portal`.
  - **Sidebar:**
    - An `<aside>` whose accessible name is the area's label ("Admin
      navigation" or "Portal navigation").
    - A dark chrome background in both themes.
    - The logo, followed by whatever the page provides in
      `content_for(:sidebar)`.
  - **Below `lg`**, the sidebar is a drawer from the left. It reuses the 3a
    `drawer` Stimulus controller:
    - A close button inside the sidebar, shown below `lg` only.
    - A backdrop.
    - Escape closes it.
    - Focus moves to the close button on open and back to the menu button on
      close.
    - The page behind doesn't scroll.
    - Same motion as 3a, mirrored to the left.
  - **From `lg` up**, the sidebar is sticky and always visible, and there is no
    menu button.
  - **Top bar** (sticky, 60px):
    - A menu button below `lg` only, with `aria-expanded` and `aria-controls`.
    - The page title from `content_for(:page_title)`. It falls back to the area
      name ("Admin" or "Client portal").
    - The theme toggle.
  - **Main area:** `main#main` with responsive padding, plus the flash region.
- **`admin` and `portal` layouts.** Thin files: each sets `<html>` (default
  `nodeva-light`) and renders the app shell with its own area name and label.
- **Sidebar link styling**, taken from the prototype's `.nav-item`:
  - `.sidebar-link`: at least 40px tall, with a hover state.
  - `aria-current="page"` shows the active background, mint text and a teal
    inset bar.
  - `.sidebar-label` styles group headings.
  - Feature 6 supplies the real, policy-filtered items.
- **Sidebar icons and desktop collapse** (added at the user's request during
  implementation):
  - **Icons:**
    - `IconHelper#icon(name)` renders decorative inline SVG line icons from
      the prototypes. The markup is a fixed internal constant, and the SVG is
      `aria-hidden`.
    - `sidebar_link_to(label, path, icon:, current:)` renders an icon, a
      `.sidebar-text` label and `title`.
    - Feature 6 builds the real items with it.
  - **Desktop collapse:**
    - A top-bar toggle, from `lg` only ("Collapse sidebar" or "Expand
      sidebar", with `aria-expanded` and `aria-controls="app-sidebar"`),
      driven by a new `sidebar` Stimulus controller.
    - The sidebar shrinks from 248px to a 72px icon rail, with a 300ms
      grid-column animation.
    - In the rail, labels, group headings and the wordmark are hidden visually
      but stay in the accessible name. `title` shows the label on hover.
  - **Remembered state:** the choice is kept in a `sidebar` cookie
    (`collapsed` or `expanded`) and read server-side by `sidebar_collapsed?`,
    so the page doesn't jump on load.
  - **Phone and tablet:** below `lg`, the drawer is always full width.
  - **Reduced motion:** the animation is turned off.
- **Cross-layout theme sync.**
  - Each layout writes its resolved theme to `<body data-theme-name>`.
  - In `app/javascript/application.js`, a `turbo:before-render` listener copies
    the incoming body's value to `<html data-theme>`.
  - Without this, a Turbo visit from a public page (dark default) to an app page
    (light default) with no theme cookie would stay dark, because Turbo keeps
    the existing `<html>` element.
- **Mailer layouts.**
  - **`mailer.html.erb`:**
    - Table-based and responsive, at most 600px wide.
    - Inline styles only, from brand values. No Tailwind and no images.
    - A "Nodeva Digital" text wordmark header in teal-700 `#0F766E`.
    - A white content card on Cloud White `#F8FAFC`.
    - A footer: "Nodeva Digital · Digital products. Built to perform."
  - **`mailer.text.erb`:** the content, then the same footer as plain text.
  - `ApplicationMailer` keeps `layout "mailer"`. The `from` address waits for
    feature 16 (Resend and `MAIL_FROM`).
- **Development-only layout preview.**
  - Served by `Dev::LayoutPreviewsController#show`.
  - Route: `GET /dev/layouts/:layout` (`dev_layout_preview`). It is drawn only
    when `Rails.env.local?`, which covers development and test.
  - Allowed layouts: `public`, `auth`, `admin`, `portal`. Anything else returns
    404.
  - Each renders a sample page in that layout:
    - Sample sidebar items use the labels from design-system §6.3 and §6.4.
      They link to `#` and are visibly marked "Preview".
    - A sample page title.
    - A sample notice flash.
  - No auth exists yet, so the preview skips no security check. It never exists
    in production, and feature 4's styleguide may absorb it.
- **Docs:**
  - Tick P1-11 in `docs/project-plan.md`.
  - Update `docs/design-system.md` §6.2–§6.5 to match the build: the sidebar
    drawer, the content slots, the theme sync and the mailer layout.
  - Mention the dev preview route in `docs/design-system.md` §6.

## Out of scope

- **Feature 5:** authentication, the top-bar user menu and sign out, and a
  sidebar footer with the user's name.
- **Feature 6:** policy-filtered sidebar items, real admin and portal routes,
  base controllers, and the portal organisation switcher.
- **Feature 4:** breadcrumbs, the page header component, and toast
  auto-dismiss.
- **P3:** global search and the notifications bell.
- **Feature 16:** sending email, the `from` address, mailer previews (they come
  with the first mailer) and the delivery log.
- **axe-core:** not installed.

## Build loop

`workflow.stepReview` is `feature`, so implement every step, then present one
review packet. `checkpointCommits` is `disabled`, so make no step commits.
`/complete` makes the single feature commit and deletes `prototypes/`.

## Build steps

- [x] 1. **Shared partials and the dev preview.**
  - Extract `_theme_toggle` and `_skip_link` and use them in the public layout.
  - Add the `Dev::LayoutPreviewsController`, its view and the local-only route,
    rendering the public layout with sample content.
  - Request spec `spec/requests/dev/layout_previews_spec.rb`:
    - `/dev/layouts/public` returns 200 with `data-theme="nodeva-dark"`.
    - `/dev/layouts/nope` returns 404.
  - Done when:
    - that spec and the existing public layout specs pass
    - `RAILS_ENV=production APP_HOST=nodeva.example.test bin/rails routes`
      lists no `/dev/` route
- [x] 2. **Auth layout.**
  - Add `layouts/auth.html.erb` and make it available to the preview.
  - The request spec asserts:
    - `nodeva-light` by default, and `nodeva-dark` with `theme=dark`
    - the skip link and `main#main` are present
    - the logo links home
    - there is no `nav` element
  - Done when the spec passes.
- [x] 3. **App shell, admin and portal layouts.**
  - Add the shell partial and both layouts.
  - In `application.css`, add the per-theme sidebar chrome properties,
    `.sidebar-link` and `.sidebar-label`, and the left-drawer motion variant.
  - The request spec asserts, for both admin and portal:
    - `nodeva-light` by default
    - an `aside` with the right accessible name, containing the preview items
    - the top-bar title
    - the menu button's `aria-controls` points at the sidebar id
    - the theme toggle and `main#main` are present
  - System spec `spec/system/app_layout_spec.rb`, on the admin preview:
    - **375×812:**
      - the menu button opens the sidebar from the left, with focus on its
        close button
      - Escape closes it and returns focus to the menu button
      - a backdrop tap also closes it
    - **1280×900:** the sidebar is visible and the menu button is hidden.
    - **Any size:** the top-bar theme toggle switches the theme.
  - Done when the request and system specs pass.
- [x] 4. **Cross-layout theme sync.**
  - Add the `turbo:before-render` listener and `<body data-theme-name>` to
    every layout.
  - System spec, with no cookie set:
    - visit `/dev/layouts/public`, which is dark
    - `Turbo.visit` to `/dev/layouts/admin`: `<html data-theme>` becomes
      `nodeva-light`
    - a Turbo visit back: `<html data-theme>` returns to `nodeva-dark`
  - Done when that spec passes.
- [x] 5. **Mailer layouts.**
  - Rewrite `mailer.html.erb` and `mailer.text.erb`.
  - `spec/mailers/layout_spec.rb` uses a probe mailer, defined with
    `stub_const`, that renders HTML and text bodies through the layout. It
    asserts:
    - the HTML part has the wordmark, the 600px table, the footer text and the
      yielded content
    - the HTML has no `<script>` and no `class="` (no Tailwind classes)
    - the text part ends with the footer
  - Done when the spec passes.
- [x] 6. **Visual check and docs.**
  - On the running server, check the auth, admin and portal previews against
    the prototype shells:
    - at 375, 768 and 1280px
    - in both themes
    - with the drawer open at 375px
  - Save screenshots in `.playwright-mcp/` and remove the folder afterwards.
  - Update the docs.
  - Done when:
    - there is no horizontal scroll or layout breakage
    - the docs match the build
    - `bin/ci` passes every step

## Files / areas

- **New layouts:** `app/views/layouts/auth.html.erb`, `admin.html.erb`,
  `portal.html.erb`.
- **New shared partials:** `app/views/layouts/shared/_app_shell.html.erb`,
  `_theme_toggle.html.erb`, `_skip_link.html.erb`.
- **`app/views/layouts/public.html.erb`:** uses the extracted partials and adds
  `data-theme-name`.
- **Mailer layouts:** `app/views/layouts/mailer.html.erb`, `mailer.text.erb`.
- **Dev preview (new):** `app/controllers/dev/layout_previews_controller.rb`
  and `app/views/dev/layout_previews/show.html.erb`.
- **`config/routes.rb`:** the local-only `dev` scope.
- **`app/assets/tailwind/application.css`:** sidebar tokens, `.sidebar-link`,
  `.sidebar-label`, and the left-drawer variant.
- **`app/javascript/application.js`:** the theme sync listener.
- **New specs:** `spec/requests/dev/layout_previews_spec.rb`,
  `spec/system/app_layout_spec.rb`, `spec/mailers/layout_spec.rb`.
- **Docs:** `docs/project-plan.md`, `docs/design-system.md`.

## Data / contracts

### Layout theme defaults

| Layout | Default `data-theme` |
|---|---|
| `public` | `nodeva-dark` |
| `auth` | `nodeva-light` |
| `admin` | `nodeva-light` |
| `portal` | `nodeva-light` |

All four go through `theme_name(default:)`, so a valid `theme` cookie wins.
`<body data-theme-name>` carries the same resolved value.

### Content slots

| Slot | Used for | Default |
|---|---|---|
| `content_for(:title)` | `<title>`, through the shared head | none |
| `content_for(:page_title)` | the app top-bar heading text | the area name |
| `content_for(:sidebar)` | app sidebar navigation (`.sidebar-link`, `.sidebar-label`) | empty |

Slot content goes through normal ERB escaping, and pages build their links
with `link_to`.

### Sidebar chrome properties

Defined per theme and taken from `prototypes/theme.css`:

| Property | `nodeva-light` | `nodeva-dark` |
|---|---|---|
| `--sidebar-bg` | `#162338` | `#080D18` |
| `--sidebar-hover` | `#1E2D45` | `#162338` |
| `--sidebar-text` | `#E2E8F0` | `#E2E8F0` |
| `--sidebar-muted` | `#94A3B8` | `#94A3B8` |
| `--sidebar-border` | `rgba(226,232,240,0.10)` | `rgba(226,232,240,0.10)` |
| `--sidebar-active-bg` | `rgba(20,184,166,0.16)` | `rgba(20,184,166,0.16)` |
| `--sidebar-active-text` | `#5EEAD4` | `#5EEAD4` |

### Ids and labels

| Element | Admin | Portal |
|---|---|---|
| Sidebar id | `app-sidebar` | `app-sidebar` |
| Sidebar accessible name | "Admin navigation" | "Portal navigation" |
| Area name (title fallback) | "Admin" | "Client portal" |

The menu button's accessible name is "Open navigation". The close button's is
"Close navigation".

### Dev preview

- `params[:layout]` must be one of `%w[ public auth admin portal ]`. Anything
  else raises `ActionController::RoutingError`, which returns 404.
- Only the allowlisted string is passed to `render layout:`.
- The route sits inside `if Rails.env.local?` in `config/routes.rb`.

### Mailer brand values

All inline:

| Use | Value |
|---|---|
| Page background | `#F8FAFC` |
| Card | `#FFFFFF`, with a `#E2E8F0` border |
| Body text | `#0B1220` |
| Muted text | `#64748B` |
| Wordmark | `#0F766E` |
| Font stack | `Inter, Arial, Helvetica, sans-serif` |

## Testing

| Purpose | Command |
|---|---|
| Fast | `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"` |
| Browser | `bundle exec rspec spec/system` |
| Final | `bin/ci` |

- The production routes check in step 1 is command evidence.
- The visual check in step 6 needs the running server.

## Notes for the AI

- **Drawer:** reuse `drawer_controller.js` unchanged if possible, since it's
  generic over its targets and open class.
  - The left variant is CSS only: `.nav-panel-start` starts at
    `translate: -100% 0`, and the open state is shared with the right drawer.
  - From `lg`, utilities (`lg:visible lg:translate-none lg:sticky`) override
    the component layer's hidden state.
- **Sidebar link class:** don't reuse the 3a `.nav-item` class. It drives the
  drawer's stagger animation, so sidebar links use `.sidebar-link`.
- **Every layout:** keep `<main id="main" tabindex="-1">`, and keep the skip
  link as the first focusable element.
- **Colours:** no hard-coded colours in app views beyond the sidebar chrome
  properties. Mailer inline hex values are expected.
- **Theme sync:** the listener accepts only `nodeva-light` or `nodeva-dark`
  from the incoming body and ignores anything else.
- **Commits:** no AI attribution.

## Implementation notes

- **Page and surface tokens.** The app shell and auth page use `--app-bg`
  (light `#F8FAFC`, dark `#0B1220`), and surfaces (the top bar, the auth card,
  the preview cards) use `--app-surface` (light `#FFFFFF`, dark `#162338`).
  These are the prototype's `--bg`/`--surface` pair. Using daisyUI
  `base-200`/`base-100` made dark-mode cards darker than the page, which
  inverts the prototype. Found during the visual check.
- **Flash toasts.** They now sit at `top-18`/`z-25`, below the headers and
  under the drawers and backdrops. At the top-right they covered the app
  top-bar theme toggle (a system spec caught it), and at `z-40` they floated
  over the open sidebar.
- **Theme sync check.** With the listener disabled, the spec failed
  ("expected nodeva-light, got nodeva-dark"), which proves the gap was real.
- **Production routes.** `RAILS_ENV=production … bin/rails routes` listed no
  `/dev/` route. In development and test, `dev_layout_preview GET
  /dev/layouts/:layout`.
- **Visual check.** Done on the running server for:
  - admin at 375 (light, closed and open), 768 (dark) and 1280 (dark)
  - portal at 375 and 1280 (light)
  - auth at 375 (dark) and 1280
  - There's no horizontal scroll anywhere, and the auth card is capped at
    448px. The screenshots in `.playwright-mcp/` were removed.
- **Toast pop-in.** The washed-out toast in the screenshots is daisyUI's
  `toast` pop-in animation. Computed opacity is 1, with white on emerald-700.
- **Sidebar revision measurements.** On the running server, collapse
  animated 248 → 121 → 83 → 75 → 72px over about 300ms, with no horizontal
  scroll. The collapsed state survived a reload through the cookie. The phone
  drawer stays full width with the cookie set. The menu button selector in
  specs is now `aria-label='Open navigation'`, because the collapse toggle
  also points at `app-sidebar`.



<!-- blueprint:completion {"schemaVersion":2,"specBytes":17441,"specSha256":"e1d4d8cc9793e71b0d1a7bc5090421b165466a6c0d047c9838a5239c09beeb3b","branch":"refs/heads/feature/app-auth-and-mailer-layouts","head":"4886d58336094e464fccc20c8d784f1a829f6ff5","baseRef":"refs/heads/main","baseCommit":"4886d58336094e464fccc20c8d784f1a829f6ff5","sourceTree":"67cf305ae2a3c607824f56599be064ce98147a0f","landing":"local-merge","absentOptional":[]} -->

## Try it now

1. Open http://localhost:3000/dev/layouts/admin at desktop width. Every sidebar item has an icon. Click the panel icon left of "Admin preview" and the sidebar slides down to an icon rail; hover an icon to see its label. Reload, and it stays collapsed.
2. Click the moon icon in the top bar. The page turns dark and the sidebar stays dark.
3. Narrow the window below 1024px and click the menu button. The sidebar slides in from the left at full width with icons and labels. Press Escape or tap the dimmed area to close it.
4. Open http://localhost:3000/dev/layouts/auth for the centred auth card, and /dev/layouts/portal for the shorter portal sidebar.
