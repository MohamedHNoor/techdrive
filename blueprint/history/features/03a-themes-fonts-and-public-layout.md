# Feature: Themes, fonts and public layout

**From build-plan:** feature 3a
**Build attempt:** 1
**Branch:** feature/themes-fonts-and-public-layout
**Status:** verified

## Goal

Bring the approved brand look into the real app:

- the two daisyUI themes, `nodeva-dark` and `nodeva-light`
- self-hosted brand fonts
- a site-wide light/dark toggle remembered in a cookie
- a shared head and flash region
- a skip link
- the public layout, with its right-side mobile drawer, applied to the home page

These are tasks P1-08 and P1-09, plus the public half of P1-11
(`docs/project-plan.md`), under ADR-019 and ADR-027. Feature 3b adds the auth,
admin, portal and mailer layouts.

## Design reference

- `prototypes/theme.css`: brand constants and the semantic light and dark
  tokens.
- `prototypes/home.html`: the header, the right-side drawer, the theme toggle,
  the footer and the inline SVG logo mark. Use only these parts; the hero and
  sections belong to feature 15.
- `docs/design-system.md`:
  - §2–§4 tokens, contrast and themes
  - §5 typography
  - §6.1 public layout
  - §9 accessibility checklist
- Viewports: mobile-first, then tablet at 768px (`md`), then desktop at 1024px
  (`lg`).
- Keep `prototypes/` after this feature. Feature 3b still needs the admin and
  portal mockups, so the folder is deleted when 3b completes.

## In scope

- **Fonts (P1-08).**
  - Latin-subset `woff2` files in `app/assets/fonts/`:
    - Inter (variable)
    - Space Grotesk (variable)
    - JetBrains Mono (variable)
  - Each file comes with its SIL OFL licence text.
  - `@font-face` rules with `font-display: swap` in
    `app/assets/tailwind/application.css`.
  - `@theme` tokens `--font-sans`, `--font-heading`, `--font-mono` and the brand
    colours (design-system §2).
- **Themes (P1-09).**
  - Built-in daisyUI themes off (`themes: false`).
  - Two `@plugin "./daisyui-theme.mjs"` blocks with exactly the values in
    design-system §4: `nodeva-light` is the CSS default and `nodeva-dark` is
    the alternative.
  - A few extra custom properties per theme for chrome the daisyUI tokens
    don't cover: header background, footer that stays dark, focus ring (see
    Data / contracts).
  - Contrast is re-measured by a spec over the final CSS values.
- **Theme selection (ADR-027).**
  - The `theme` cookie (`light` or `dark`) overrides the layout default. The
    server renders `<html data-theme="nodeva-light|nodeva-dark">`, so the page
    never flashes the wrong theme.
  - The public layout defaults to `nodeva-dark`.
  - Any other cookie value is ignored.
- **Theme toggle.**
  - A sun/moon `<button>` in the public header.
  - Its accessible name is the action: "Switch to light mode" or "Switch to
    dark mode".
  - A Stimulus `theme` controller flips `data-theme` on `<html>`, writes the
    cookie and updates the label. No reload is needed.
- **Shared head** (`layouts/shared/_head`):
  - charset, viewport, title
  - `csrf_meta_tags`, `csp_meta_tag`
  - existing icons, stylesheet, `javascript_importmap_tags`
- **Flash region** (`layouts/shared/_flash`):
  - renders `notice` and `alert` messages as daisyUI alerts in a toast
    container
  - `notice` uses `role="status"`, `alert` uses `role="alert"`
  - messages are escaped plain text
  - auto-dismiss comes with the feature 4 `toast` controller
- **Skip link:** "Skip to content" is the first focusable element and targets
  `<main id="main" tabindex="-1">`.
- **Public layout** (`layouts/public.html.erb`), mobile-first:
  - **Sticky header:**
    - logo (inline SVG mark plus the "Nodeva DIGITAL" wordmark, linking home)
    - desktop nav, from `lg` up
    - theme toggle
    - menu button, below `lg` only
  - **Right-side drawer** for mobile and tablet, as specified in design-system
    §6.1:
    - a dimmed backdrop
    - a close button
    - the nav links
    - closes on Escape, a link tap or a backdrop tap
    - focus goes to the close button on open and back to the menu button on
      close
    - the menu button's `aria-expanded` stays in sync
    - built as a Stimulus `drawer` controller
  - **Footer** that stays dark in both themes: logo, the PRD tagline "Digital
    products. Built to perform.", and "© <current year> Nodeva Digital".
- **Navigation source.**
  - The `public_nav_links` helper returns `[["Home", root_path]]` for now, and
    the current link gets `aria-current="page"`.
  - Feature 11 replaces this with CMS navigation links. Pages that don't exist
    yet (services, contact, sign in) are not linked.
- **Wire-up.**
  - `PagesController` uses `layout "public"`.
  - The default `layouts/application.html.erb` is removed; the shared partials
    replace it.
  - The home page content is unchanged; feature 15 replaces it.
- **Motion and favicon (added at the user's request during implementation):**
  - **Drawer motion:** the panel slides in and out over 380ms with an ease-out
    curve, and the backdrop fades. Visibility switches instantly on open, so
    focus can move into the panel, and only after the slide-out on close. Links
    fade in one after another. The page behind the open drawer doesn't scroll.
    A drawer link to the current page only closes the drawer; it doesn't
    navigate.
  - **Smooth anchor scrolling** (`smooth-scroll` controller): in-page `#`
    links, including the skip link, glide to their target, focus it and update
    the hash. Turbo page visits still jump to the top instantly.
    `scroll-padding-top` keeps targets clear of the sticky header.
  - **Header reacts on scroll** (`sticky-header` controller): past 8px of
    scroll, the header fades in a shadow and a more solid background
    (`--header-bg-scrolled`).
  - **Reveal on scroll** (`reveal` controller): an element fades and slides up
    once as it enters the viewport.
    - Content stays visible without JavaScript.
    - Anything already on screen is left alone.
    - It is applied to the footer now and will be applied to the homepage
      sections in feature 15.
  - **Reduced motion:** all of this turns off when reduced motion is
    requested.
  - **Favicon:** the user-supplied N mark becomes `public/favicon-32.png` (tab),
    `public/icon.png` (512px, PWA manifest) and `public/apple-touch-icon.png`
    (180px, the mark centred on a solid Midnight square). The Rails placeholder
    `public/icon.svg` is removed.
  - **Logo mark:** the header, drawer and footer logo uses the same artwork,
    trimmed to `app/assets/images/nodeva-mark.png` (78×64, shown 32px tall,
    `alt=""` because the link has the accessible name). It replaces the
    prototype's simplified SVG mark.
- **Docs:**
  - Tick P1-08 and P1-09 in `docs/project-plan.md` and note that P1-11 is
    partly done.
  - Update `docs/design-system.md`:
    - §4 `data-theme` names and cookie handling
    - §6.1 the drawer is a custom Stimulus drawer, not the daisyUI checkbox
      drawer (see Notes)
    - §10 `theme` and `drawer` controllers built in 3a

## Out of scope

- **Feature 3b:** the auth, admin, portal and mailer layouts, the app sidebar
  drawer, the toggle in the app top bar, and the dev layout preview.
  - 3b also handles theme defaults across layouts with Turbo, where a public
    page (dark default) links to an app page (light default).
- **Header CTAs:** the "Start a Project" button and "Client sign in" link, plus
  social and contact footer content. Their pages and site settings don't exist
  yet (features 5, 10, 15 and 16).
- **The hero, homepage sections and hero image** (feature 15).
- **Feature 4:** the `toast`, `modal` and `confirm` controllers, other
  components, and removing `hello_controller.js`.
- **axe-core checks** (testing-strategy). No axe tooling is installed. This
  feature uses targeted keyboard and ARIA system specs instead.

## Build loop

`workflow.stepReview` is `feature`, so implement every step, then present one
review packet. `checkpointCommits` is `disabled`, so make no step commits.
`/complete` makes the single feature commit.

## Build steps

- [x] 1. **Fonts.**
  - Download the three Latin `woff2` files and their OFL licence texts from the
    Fontsource packages on jsDelivr, at exact pinned versions recorded in the
    spec notes. This needs network access, so ask before fetching.
  - Add `@font-face` rules and the `@theme` font and brand-colour tokens.
  - Done when:
    - `bin/rails tailwindcss:build` succeeds
    - a production asset build
      (`RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile`)
      emits digested font files
    - the compiled `public/assets/tailwind-*.css` refers to the digested font
      URLs
    - `bin/rails assets:clobber` afterwards leaves no `public/assets`
- [x] 2. **Themes and contrast.**
  - Replace the placeholder theme block with the two themes from design-system
    §4 plus the extra chrome properties.
  - Add `spec/design/theme_contrast_spec.rb`. It parses the two theme blocks
    from `app/assets/tailwind/application.css` and asserts every
    `--color-X`/`--color-X-content` pair, and `base-content` on base-100/200/300,
    reaches at least 4.5:1 (WCAG relative luminance).
  - Done when the spec passes and the Tailwind build succeeds.
- [x] 3. **Shared head, flash, theme helper and public layout.**
  - Add the `_head` and `_flash` partials, the `theme_name(default:)` helper,
    `public_nav_links`, and the `public` layout with header, footer and skip
    link (no JavaScript yet).
  - Point `PagesController` at it and delete `application.html.erb`.
  - Request spec `spec/requests/public_layout_spec.rb`. With no cookie, `GET /`
    renders:
    - `<html lang="en-NZ" data-theme="nodeva-dark">`
    - a skip link to `#main` before the header
    - `main#main`
    - a header nav with `aria-current="page"` on Home
    - the footer tagline
  - It also checks that `theme=light` gives `nodeva-light`, and `theme=evil`
    or a script payload gives `nodeva-dark`.
  - View spec `spec/views/layouts/shared/_flash.html.erb_spec.rb`: notice and
    alert render with the right roles, and HTML in a message is escaped.
  - Done when those specs and the existing suite pass.
- [x] 4. **Theme toggle and drawer behaviour.**
  - Add the `theme_controller.js` and `drawer_controller.js` Stimulus
    controllers, wired into the layout.
  - System specs in `spec/system/public_layout_spec.rb`:
    - **Theme toggle:**
      - the toggle switches `data-theme` and its label
      - after a reload the choice persists, so the cookie works
    - **Mobile drawer** (375×812):
      - the menu button opens the drawer, `aria-expanded="true"`, and focus is
        on the close button
      - Escape closes it and returns focus to the menu button
      - a backdrop click closes it
      - tapping a link closes it
    - **Desktop** (1280×900): the header nav is visible and the menu button is
      hidden.
    - **Keyboard:** the first Tab focuses the skip link.
    - **Scrolling:**
      - the header gains `is-scrolled` past the top and loses it at the top
      - an anchor link glides to its target, focuses it and sets the hash
      - off-screen `reveal` content is pending until it scrolls into view
  - Done when `bundle exec rspec spec/system` passes.
- [x] 5. **Visual check and docs.**
  - With a running app, compare the header, drawer and footer against
    `prototypes/home.html`:
    - in both themes
    - at 375, 768 and 1280px
  - Take screenshots and save them outside the repo. Ask the user to start
    `bin/dev` if no server is running.
  - Update the docs listed in scope.
  - Done when:
    - the screenshots show no layout breakage or horizontal scroll at any width
    - the docs match the build
    - `bin/ci` passes every step

## Files / areas

- `app/assets/fonts/`, new: three `woff2` files and the OFL licence texts
- `app/assets/tailwind/application.css`
- `app/views/layouts/public.html.erb`, new
- `app/views/layouts/shared/_head.html.erb`, new
- `app/views/layouts/shared/_flash.html.erb`, new
- `app/views/layouts/shared/_logo.html.erb`, new: the logo mark image and
  wordmark, also used by 3b
- `app/views/layouts/application.html.erb`, removed
- `app/helpers/application_helper.rb`: `theme_name`, `public_nav_links`
- `app/controllers/pages_controller.rb`: `layout "public"`
- `app/javascript/controllers/theme_controller.js`, new
- `app/javascript/controllers/drawer_controller.js`, new
- `app/javascript/controllers/smooth_scroll_controller.js`,
  `sticky_header_controller.js` and `reveal_controller.js`, new
- `public/favicon-32.png` and `public/apple-touch-icon.png`, new;
  `public/icon.png`, replaced; `public/icon.svg`, removed
- `spec/support/system.rb`: `Capybara.enable_aria_label = true`
- `spec/design/theme_contrast_spec.rb`, new
- `spec/requests/public_layout_spec.rb`, new
- `spec/views/layouts/shared/_flash.html.erb_spec.rb`, new
- `spec/system/public_layout_spec.rb`, new
- `docs/project-plan.md`, `docs/design-system.md`

## Data / contracts

### Theme cookie

Defined by ADR-027.

| Property | Value |
|---|---|
| Name | `theme` |
| Values | `light` or `dark`; anything else is ignored |
| Attributes when set by JavaScript | `path=/`, `max-age=31536000`, `SameSite=Lax`; `Secure` when the page is HTTPS |
| Server use | read only, and only through `theme_name` |
| HttpOnly | No. The JavaScript toggle must write it. It holds no secrets. |

### `theme_name(default:)`

- Returns `"nodeva-light"` for the cookie value `light`.
- Returns `"nodeva-dark"` for `dark`.
- Otherwise returns `default`.
- The output always comes from that fixed allowlist and is never interpolated
  from the raw cookie.

### `data-theme` values

- Exactly the daisyUI theme names `nodeva-light` and `nodeva-dark`, placed on
  `<html>`.
- The prototype's `light`/`dark` attribute values are not used.

### Extra chrome properties

Declared under each `[data-theme="nodeva-*"]` and taken from
`prototypes/theme.css`:

| Property | `nodeva-light` | `nodeva-dark` |
|---|---|---|
| `--header-bg` | `rgba(255,255,255,0.88)` | `rgba(11,18,32,0.88)` |
| `--footer-bg` | `#0B1220` | `#080D18` |
| `--footer-text` | `#E2E8F0` | `#E2E8F0` |
| `--footer-muted` | `#94A3B8` | `#94A3B8` |
| `--footer-border` | `rgba(226,232,240,0.10)` | `rgba(226,232,240,0.10)` |
| `--focus-ring` | `#0369A1` | `#38BDF8` |

The footer stays dark in both themes.

### Stimulus controllers

**`theme`:**
- Attached to the toggle button.
- `toggle()` reads `<html data-theme>`, swaps between the two names, writes
  the cookie and sets the button's `aria-label`.

**`drawer`:**
- Targets: `button`, `panel`, `backdrop`, `close`.
- Actions:
  - `open()` and `close()`
  - Escape on `keydown@document`
  - a click on a link inside the panel
- Behaviour:
  - Open state is a class on the header.
  - When closed, the panel and backdrop use `visibility: hidden`, so the
    closed panel is not focusable.
  - Respect `prefers-reduced-motion`: no transition when reduced.

### Font files

| Font | Package | Range |
|---|---|---|
| Inter | `@fontsource-variable/inter` | weights 100–900 |
| Space Grotesk | `@fontsource-variable/space-grotesk` | weights 300–700 |
| JetBrains Mono | `@fontsource-variable/jetbrains-mono` | weights 100–800 |

- Use the Latin `wght-normal` file from each package.
- `@font-face` uses `url("/<file>.woff2")` logical paths, so Propshaft can
  digest them.
- Record the exact package versions in the implementation notes.

## Testing

| Purpose | Command |
|---|---|
| Fast | `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"` |
| Browser | `bundle exec rspec spec/system` |
| Final | `bin/ci` |

- The production asset build in step 1 is command evidence, not a spec.
- The visual check in step 5 needs a running server and screenshots.
- No axe check: axe tooling is not installed.

## Notes for the AI

- Use Context7 for daisyUI 5 theme plugin syntax and Tailwind v4 `@theme` and
  `@font-face`, and confirm how Propshaft rewrites `url()` before step 1.
- **Why the drawer deviates from design-system §6.1:** the doc names daisyUI's
  `drawer drawer-end`, which is driven by a checkbox and a `<label>`. The same
  section also requires a real `<button>` with `aria-expanded` and focus
  management. The custom Stimulus drawer from `prototypes/home.html` meets the
  stated behaviour, so build that and record the change in §6.1.
- Keep every colour coming from daisyUI semantic classes or the custom
  properties above, with no hard-coded hex in views. The SVG logo gradient
  stops may use the brand `@theme` colours.
- Inline `style=""` is allowed (ADR-028). Inline `<script>` is not needed: the
  server renders the theme, so the layout has no pre-paint script.
- Escape all user-facing dynamic text with ERB's default escaping. Never use
  `html_safe` or `raw` on flash or cookie values.
- Touch targets must be at least 24px; use 44px for the menu, close and
  toggle buttons, as in the prototype. Show a visible focus ring with
  `--focus-ring` on every interactive element.
- No AI attribution in commits.

## Implementation notes

- **Fonts:** Fontsource `@fontsource-variable/inter`, `space-grotesk` and
  `jetbrains-mono`, all at version 5.3.0, Latin `wght-normal` files plus their
  LICENSE texts. A production asset build emitted
  `inter-latin-wght-normal-1f021a24.woff2` (and the other two), and the
  compiled CSS refers to the `/assets/...-<digest>.woff2` URLs.
  `assets:clobber` was run afterwards.
- **Fonts on a running server:** a running dev server must be restarted once
  so Propshaft picks up the new `app/assets/fonts/` folder.
- **Drawer link to the current page:** the drawer link to the current page
  calls `drawer#follow`, which only closes the drawer. A system spec proves
  `<main>` is not replaced, and the spec failed with the old `drawer#close`
  wiring.
- **Drawer motion and focus:** visibility flips at once on open and is delayed
  on close. Transitioning visibility from `hidden` left the panel hidden at
  time zero, so `focus()` on the close button was ignored.
- **Smooth scrolling:** `smooth-scroll` scrolls per click instead of using CSS
  `scroll-behavior`, so Turbo visits still start at the top instantly.
- **Visual check:** done on the running server at 375, 768 and 1280px in both
  themes. There is no horizontal scroll at any width, the menu button shows
  only below `lg`, and the desktop nav only from `lg`. The footer was
  realigned with the header at 1280px (both logos start at 64px). The
  screenshots were in `.playwright-mcp/`, which has been removed.
- **CSP and framing:** a framing attempt was refused by
  `frame-ancestors 'none'`, which confirms the feature 2 CSP holds.



<!-- blueprint:completion {"schemaVersion":2,"specBytes":18651,"specSha256":"82e6dceb874a49a3cc405910759cef4b3e490af1e2cc4f5357e7b3ed2aecab80","branch":"refs/heads/feature/themes-fonts-and-public-layout","head":"83a65884caa35435d434d9cee766b449ee7be8be","baseRef":"refs/heads/main","baseCommit":"83a65884caa35435d434d9cee766b449ee7be8be","sourceTree":"c650f90f1ab633752d95ce5eed60df321d93d185","landing":"local-merge","absentOptional":[]} -->

## Try it now

1. Open http://localhost:3000. It starts dark with the N logo. Click the sun icon and the whole page switches to light. Reload, and it stays light.
2. Narrow the window below 1024px and click the menu button. The drawer slides in from the right and its links fade in. Press Escape, tap the dimmed area or tap **Home**, and it slides back out with no reload.
3. Press Tab once on a fresh page load. "Skip to content" appears at the top left. Press Enter, and focus moves to the page content.
