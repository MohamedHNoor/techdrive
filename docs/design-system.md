# Design System

Tailwind CSS v4 (CSS-first configuration) and daisyUI 5 themes, layouts and
reusable components for Nodeva Digital. Source: PRD §20. Decisions: ADR-006
(ERB partial components), ADR-019 (self-hosted fonts).

## 1. Current setup (inspected)

- `tailwindcss-rails` 4.6 builds `app/assets/tailwind/application.css` into
  `app/assets/builds/tailwind.css` (`bin/rails tailwindcss:build`, or
  `tailwindcss:watch` through `bin/dev`).
- daisyUI 5.7.50 is vendored as `app/assets/tailwind/daisyui.mjs` and
  `daisyui-theme.mjs` and loaded with `@plugin`. No Node toolchain is needed.
- There is no `tailwind.config.js`; all configuration lives in CSS (PRD §28.6).

## 2. Brand tokens

The PRD palette matches Tailwind's default palette exactly, which makes
derived shades easy to justify:

| Brand token | Hex | Tailwind equivalent |
|---|---|---|
| Midnight | `#0B1220` | (custom, darker than slate-950) |
| Navy | `#162338` | (custom) |
| Teal | `#14B8A6` | teal-500 |
| Sky Blue | `#38BDF8` | sky-400 |
| Mint | `#5EEAD4` | teal-300 |
| Indigo | `#6366F1` | indigo-500 |
| Slate | `#334155` | slate-700 |
| Light Grey | `#E2E8F0` | slate-200 |
| Cloud White | `#F8FAFC` | slate-50 |

Brand tokens are also exposed as Tailwind theme colours for the rare cases
where a daisyUI semantic colour does not fit (for example hero gradients):

```css
@theme {
  --color-midnight: #0B1220;
  --color-navy: #162338;
  --color-brand-teal: #14B8A6;
  --color-brand-sky: #38BDF8;
  --color-brand-mint: #5EEAD4;
  --color-brand-indigo: #6366F1;

  --font-heading: "Space Grotesk", ui-sans-serif, system-ui, sans-serif;
  --font-sans: "Inter", ui-sans-serif, system-ui, sans-serif;
  --font-mono: "JetBrains Mono", ui-monospace, SFMono-Regular, monospace;
}
```

Use daisyUI semantic classes (`bg-base-100`, `text-primary`, `btn-primary`)
everywhere else, so both themes work without per-theme classes (PRD §28.7).

## 3. Contrast analysis (WCAG 2.2 AA)

Measured contrast ratios (AA needs 4.5:1 for normal text, 3:1 for large text
and UI component boundaries):

| Pair | Ratio | Verdict |
|---|---|---|
| Cloud White on Midnight | 17.89 | pass |
| Light Grey on Navy | 12.79 | pass |
| Teal on Midnight | 7.52 | pass |
| Midnight on Teal (button text) | 7.52 | pass |
| **White on Teal** | **2.49** | **fail** |
| Sky Blue on Midnight | 8.74 | pass |
| Mint on Midnight | 12.66 | pass |
| Indigo on Midnight | 4.19 | fail for body text, pass for large text and UI |
| **Teal on white** | **2.49** | **fail** |
| **Sky Blue on white** | **2.14** | **fail** |
| Indigo on white | 4.47 | fail by a hair |
| teal-700 `#0F766E` on white | 5.47 | pass |
| sky-700 `#0369A1` on white | 5.93 | pass |
| indigo-600 `#4F46E5` on white | 6.29 | pass |
| Slate on white | 10.35 | pass |
| slate-500 `#64748B` on white | 4.76 | pass (muted text) |

Consequences, built into the themes below:

- Teal buttons use **Midnight text**, never white.
- The light theme uses the darker siblings teal-700, sky-700 and indigo-600
  for text, links and filled buttons, because the brand Teal, Sky and Indigo
  fail on white backgrounds. Brand Teal is still used for decorative accents
  (borders, icons, illustrations) where the 3:1 UI rule applies.
- Indigo is an accent for large text, icons and decoration in the dark theme,
  not body text.

## 4. Themes

Two custom daisyUI themes (PRD §20.3). State colours (info, success, warning,
error) are not in the brand palette; the values below are **proposed**
Tailwind palette choices that pass contrast in each theme and can be changed.

```css
/* app/assets/tailwind/application.css */
@import "tailwindcss";
@source not "./daisyui{,*}.mjs";

@plugin "./daisyui.mjs" {
  themes: false;            /* only the custom themes below are emitted */
}

@plugin "./daisyui-theme.mjs" {
  name: "nodeva-dark";
  default: false;
  prefersdark: false;
  color-scheme: dark;

  --color-base-100: #0B1220;          /* Midnight */
  --color-base-200: #162338;          /* Navy */
  --color-base-300: #1E2D45;          /* derived: one step lighter than Navy */
  --color-base-content: #F8FAFC;      /* Cloud White */
  --color-primary: #14B8A6;           /* Teal */
  --color-primary-content: #0B1220;
  --color-secondary: #38BDF8;         /* Sky Blue */
  --color-secondary-content: #0B1220;
  --color-accent: #5EEAD4;            /* Mint */
  --color-accent-content: #0B1220;
  --color-neutral: #334155;           /* Slate */
  --color-neutral-content: #E2E8F0;   /* Light Grey */
  --color-info: #38BDF8;
  --color-info-content: #0B1220;
  --color-success: #34D399;           /* proposed: emerald-400 */
  --color-success-content: #0B1220;
  --color-warning: #FBBF24;           /* proposed: amber-400 */
  --color-warning-content: #0B1220;
  --color-error: #F87171;             /* proposed: red-400 */
  --color-error-content: #0B1220;

  --radius-selector: 1rem;
  --radius-field: 0.5rem;
  --radius-box: 0.75rem;
  --size-selector: 0.25rem;
  --size-field: 0.25rem;
  --border: 1px;
  --depth: 0;
  --noise: 0;
}

@plugin "./daisyui-theme.mjs" {
  name: "nodeva-light";
  default: true;
  prefersdark: false;
  color-scheme: light;

  --color-base-100: #FFFFFF;
  --color-base-200: #F8FAFC;          /* Cloud White */
  --color-base-300: #E2E8F0;          /* Light Grey */
  --color-base-content: #0B1220;      /* Midnight */
  --color-primary: #0F766E;           /* teal-700: AA with white text */
  --color-primary-content: #FFFFFF;
  --color-secondary: #0369A1;         /* sky-700 */
  --color-secondary-content: #FFFFFF;
  --color-accent: #4F46E5;            /* indigo-600 */
  --color-accent-content: #FFFFFF;
  --color-neutral: #162338;           /* Navy */
  --color-neutral-content: #F8FAFC;
  --color-info: #0369A1;
  --color-info-content: #FFFFFF;
  --color-success: #047857;           /* proposed: emerald-700 */
  --color-success-content: #FFFFFF;
  --color-warning: #B45309;           /* proposed: amber-700 */
  --color-warning-content: #FFFFFF;
  --color-error: #B91C1C;             /* proposed: red-700 */
  --color-error-content: #FFFFFF;

  --radius-selector: 1rem;
  --radius-field: 0.5rem;
  --radius-box: 0.75rem;
  --size-selector: 0.25rem;
  --size-field: 0.25rem;
  --border: 1px;
  --depth: 0;
  --noise: 0;
}
```

Theme selection (ADR-027): every layout supports both themes. Defaults follow
PRD §20.3: `nodeva-dark` for the public layout, `nodeva-light` for auth, admin
and portal. A sun/moon toggle in the public header and app top bar switches
theme site-wide; the choice is stored in a `theme` cookie (`light` or
`dark`, written by the `theme` Stimulus controller) and rendered server-side by
`theme_name(default:)` as `<html data-theme="nodeva-light|nodeva-dark">`, so
there is no flash and no inline script. Unknown cookie values fall back to the
layout default. Built in feature 3a. The app sidebar
and public footer stay dark in both themes. In light mode the hero headline
gradient uses teal-700 to sky-700 because the brand teal and sky fail on light
backgrounds. All semantic tokens for both themes: `prototypes/theme.css`. Every colour/content pair above was
measured and passes AA for normal text (lowest: white on amber-700 at 5.02;
base-content on base-300 is 13.24 dark and 15+ light). Any change to these
values must be re-measured (task P1-09).

## 5. Typography

| Use | Font | Tailwind | Notes |
|---|---|---|---|
| Headings, nav, buttons on marketing pages | Space Grotesk (variable, 400-700) | `font-heading` | |
| Body, forms, tables | Inter (variable) | `font-sans` (default) | |
| Code, amounts in tables, IDs, document numbers | JetBrains Mono | `font-mono` | `tabular-nums` for amounts |

Fonts are self-hosted `woff2` files in `app/assets/fonts/` (all three are SIL
Open Font License, licence texts alongside), declared with `@font-face` and
`font-display: swap`. Only the Latin variable-weight subsets from Fontsource
5.3.0 are included. The `url("/<file>.woff2")` logical paths are rewritten by
Propshaft to digested asset paths; verified in a production asset build in
feature 3a.

Type scale (Tailwind defaults): page title `text-3xl` (admin) / `text-4xl
md:text-6xl` (hero), section title `text-2xl`, card title `text-lg`, body
`text-base`, meta `text-sm`. Line length capped at `max-w-prose` for long text.

## 6. Layouts

All layouts share a `shared/_head` partial (meta, CSP nonce, assets, favicons)
and a `shared/_flash` region rendered as toasts.

### 6.1 `public` (dark)
- Sticky header: logo, primary navigation from `navigation_links` (header),
  "Start a Project" button. Below `lg`, navigation collapses into a drawer
  that slides in **from the right** over a dimmed page, toggled by a real
  `<button>` with `aria-expanded` (a custom Stimulus `drawer` controller, not
  the daisyUI checkbox drawer, which cannot be driven by a button). The drawer
  has its own close button, closes on Escape, a link tap or a backdrop tap,
  moves focus to the close button on open and back to the menu button on
  close, and holds the nav links, "Start a Project" and "Client sign in".
  Reference: `prototypes/home.html`. Motion: the panel slides over 380ms with
  an ease-out curve, the backdrop fades, and links fade in staggered. The page
  behind does not scroll while open. A link to the current page only closes the
  drawer. All motion is off under `prefers-reduced-motion`.
- On scroll the sticky header fades in a shadow and a more solid background
  (`sticky-header` controller). In-page `#` links glide to their target
  (`smooth-scroll` controller). `reveal` fades content up as it scrolls into
  view.
- Logo: the N mark artwork (`app/assets/images/nodeva-mark.png`) plus the
  "Nodeva DIGITAL" wordmark, in `layouts/shared/_logo`.
- `<main id="main">` with a "Skip to content" link as the first focusable
  element.
- Footer: footer links, contact details, social links from `site_settings`,
  legal links.
- Hero (PRD §4.2): Midnight background, teal/sky accents as CSS gradients,
  laptop image as a separate `<img>` (or `<picture>` with AVIF/WebP variants)
  with meaningful alt text; headline and CTAs are HTML text, left aligned.
  **The hero image appears on desktop only (`lg`, 1024px and up)**; on mobile
  and tablet the hero is text, buttons and the facts row. Render it so small
  screens never download it: a `<picture>` whose only source has
  `media="(min-width: 1024px)"` and a tiny placeholder `img`, or render the
  element only inside an `lg`-only container with `loading="lazy"`. The image
  is a content asset supplied by the agency (OD-13).

### 6.2 `auth` (light)
Centered card for sign-in, password reset, invitation acceptance and MFA
challenge. Logo, no navigation and no theme toggle (it follows the saved
`theme` cookie). Page `--app-bg`, card `--app-surface`. Built in feature 3b.

### 6.3 `admin` (light)
- Shared app shell (`layouts/shared/_app_shell`, built in feature 3b): a dark
  sidebar (`--sidebar-*` tokens, dark in both themes), sticky from `lg`, and
  below `lg` a drawer from the left driven by the same `drawer` Stimulus
  controller as the public menu (close button, backdrop, Escape, focus return,
  scroll lock, reduced-motion aware). Top bar: menu button below `lg`,
  `content_for(:page_title)` (falls back to the area name) and the theme
  toggle. Sidebar items come from `content_for(:sidebar)`, built with
  `sidebar_link_to(label, path, icon:, current:)` (icon plus label) and
  `.sidebar-label` headings; icons come from `IconHelper#icon`. Page
  `--app-bg`, surfaces `--app-surface`.
- From `lg` a top-bar toggle collapses the sidebar to a 72px icon rail
  (`sidebar` Stimulus controller, `sidebar=collapsed|expanded` cookie read
  server-side by `sidebar_collapsed?`). Labels stay in the accessible name and
  show as `title` tooltips; the phone and tablet drawer is always full width.
- Sidebar items follow PRD §5.2 and are filtered by policy (a staff member
  without `can_view_finance` does not see Invoices or Payments).
- Top bar: page title slot, global search (P3), notifications bell with
  unread count (P3), user menu (profile, sessions, sign out).
- Content area: breadcrumbs, page header with primary action, content.

### 6.4 `portal` (light)
Same drawer pattern with a shorter sidebar: Dashboard, Projects, Messages,
Proposals, Invoices (billing users), Organisation (owners), Profile. If the
user belongs to several organisations, an organisation switcher filters the
dashboard (UI filter only; see `authorization.md` §1.5).

### 6.5 `mailer`
Table-based responsive HTML email layout with inline styles generated from a
small set of brand values (no Tailwind in email), plus a plain-text layout
(PRD §14.3). Built in feature 3b: max 600px, a "Nodeva Digital" text wordmark
in teal-700 (no images), a white card on Cloud White, and the footer
"Nodeva Digital · Digital products. Built to perform." in both parts.

### 6.6 Theme across layouts and the dev preview
Every layout writes its resolved theme to `<body data-theme-name>`, and a
`turbo:before-render` listener in `application.js` copies it to
`<html data-theme>`, because Turbo keeps the existing `<html>` element across
visits (public defaults dark, app areas light). In development and test,
`/dev/layouts/:layout` (`public`, `auth`, `admin`, `portal`) previews each
layout with sample content; the route is not drawn in production. Flash toasts
sit below the headers (`top-18`, `z-25`), under drawers and backdrops.

## 7. Components

Implemented as ERB partials in `app/views/components/` with strict locals
(ADR-006). Each component has a preview section on the `/admin/styleguide`
page so it can be checked in both themes. The route is drawn only in
development and test until authentication exists; feature 6 makes it
admin-only.

| Component | Partial / helper | Built on | Phase |
|---|---|---|---|
| Button / link button | `components/_button` | `btn`, variants primary, secondary, ghost, outline, error; sizes | P1 |
| Card | `components/_card` | `card`, `card-body` | P1 |
| Badge | `components/_badge` | `badge` | P1 |
| Status indicator | `components/_status_badge` + `status_badge(record)` helper | badge colour mapping per status (table in §8) | P1 |
| Form field (label, input, hint, error) | `components/_field` used by a custom `NodevaFormBuilder` | `fieldset`, `input`, `label` | P1 |
| Select | form builder `select` | `select` | P1 |
| Textarea | form builder `text_area` | `textarea` | P1 |
| Checkbox / toggle | form builder | `checkbox`, `toggle` | P1 |
| Error summary | `f.error_summary` renders `components/_error_summary` | `alert` with `role="alert"`, `tabindex="-1"` and `autofocus`; links use `data-turbo="false"` so following one focuses the field | P1 |
| Alert | `components/_alert` | `alert` with `role="alert"` for errors, `role="status"` for info | P1 |
| Toast (flash) | `components/_toast` + `toast` Stimulus controller, rendered by `layouts/shared/_flash` | `toast`; notices (`role="status"`) dismiss after 5 s (`data-toast-delay-value`), pausing while hovered or focused; alerts (`role="alert"`) stay; every toast has a Dismiss button; removed before Turbo caches the page | P1 |
| Modal | `components/_modal` + `modal` Stimulus controller | native `<dialog>` opened with `showModal()` (focus trapped, page inert, Escape closes), backdrop click closes, focus returned to the trigger | P1 |
| Confirmation dialog | `components/_confirm` (one per layout) + `confirm` controller setting `Turbo.config.forms.confirm` | `modal` `<dialog role="alertdialog">`; message set as text; focus starts on Cancel and returns to the trigger; optional `data-confirm-button` sets the Confirm label | P1 |
| Dropdown | `components/_dropdown` + `dropdown` Stimulus controller | `dropdown` on native `<details>`/`<summary>`, a plain list of links; Escape and outside click close it | P1 |
| Sidebar navigation | `components/_sidebar_nav` | `sidebar_link_to` and the `sidebar-link` styles (not `menu`, so the collapsed icon rail works) | P1 |
| Breadcrumbs | `components/_breadcrumbs` | `breadcrumbs` with `aria-label` | P1 |
| Empty state | `components/_empty_state` | icon, message, primary action | P1 |
| Loading state | `components/_loading` | `loading` spinner plus `aria-busy` on Turbo Frames | P1 |
| Tabs | `components/_tabs` | `tabs` with `role="tablist"` | P3 |
| Table (responsive) | `components/_table` | `table`; stacked card list below `md` | P3 |
| Pagination | Pagy nav helper styled with `join` | `join`, `btn` | P3 |
| Kanban column and card | `components/_kanban_*` + `kanban` Stimulus controller | cards, HTML5 drag and drop, stage `<select>` keyboard alternative | P3 |
| Currency display | `money(cents, currency)` helper + `components/_amount` | `font-mono tabular-nums`, always shows currency code (`NZD 1,250.00`) | P3 |
| File upload | `components/_file_upload` + Active Storage direct upload | `file-input`, progress, type and size hints | P4 |
| Timeline (activity) | `components/_timeline` | `timeline` | P3 |
| Notification bell | `components/_notification_bell` | `indicator`, `badge` | P3 |
| Progress | `components/_progress` | `progress` with label | P4 |
| Chat message list | `components/_message` | `chat` | P5 |

`NodevaFormBuilder` (`app/form_builders/`) is the default builder for every
`form_with`. Each field gets a visible label, an optional hint and inline errors;
the control carries `aria-describedby` (hint, then error ids) and
`aria-invalid` when it has errors. Forms start with `f.error_summary`, which
Turbo focuses on the 422 re-render through `autofocus`, meeting §9 without
extra JavaScript. Rails' `field_with_errors` wrapper is switched off.

Helpers rules: components never query the database; they receive data. Every
interactive component works without JavaScript where possible (links and
forms) and is enhanced by Stimulus.

### 7.1 Responsive tables

Below `md`, tables render as a list of cards: each row becomes a card with the
primary column as the title and the other columns as label/value pairs.
Implemented once in `components/_table` with a column definition array, so
every list page gets the mobile presentation automatically (PRD §20.5).

### 7.2 Currency display rules

- Always show the currency code next to amounts; never a bare `$` because NZD
  and USD both use it.
- Format: `NZD 12,500.00`, `USD 980.00`. Negative values (credits) shown as
  `-NZD 200.00` with a "credit" label, not colour alone.
- Totals for several currencies are shown as separate rows, never summed
  (PRD §5.1).

## 8. Status colour mapping

| Status group | Badge | Examples |
|---|---|---|
| Neutral / not started | `badge-ghost` | draft, pending, todo, new, deactivated (staff accounts) |
| In progress | `badge-info` | in_progress, contacted, sent, under_review, planning, invited (staff accounts) |
| Needs attention | `badge-warning` | submitted, awaiting_client, awaiting_approval, changes_requested, overdue, blocked, on_hold, quoted |
| Positive / done | `badge-success` | approved, completed, paid, accepted, won, active |
| Negative | `badge-error` | rejected, lost, failed, voided, cancelled |
| Partial | `badge-outline badge-info` | partially_paid, partially_refunded |

Status is always conveyed by the text label as well as colour (WCAG 1.4.1).

## 9. Accessibility checklist for every screen

- One `h1`; heading levels do not skip.
- All form controls have visible labels; errors listed in an alert at the top
  and linked to fields with `aria-describedby`; focus moves to the error
  summary after a failed submit.
- Visible focus ring (`focus-visible:outline` with primary colour, 2px
  offset) on every interactive element.
- Touch targets at least 24 by 24 CSS pixels (WCAG 2.2 target size).
- Modals trap focus, close on Escape, return focus to the trigger.
- Turbo Stream updates that matter (new message, payment confirmed) are
  announced through an `aria-live` region.
- Images have alt text from the CMS (`alt_text` is required unless marked
  decorative).
- Motion respects `prefers-reduced-motion`.
- Automated check: `axe-core` run in system tests on key pages (see
  `testing-strategy.md`), plus a manual keyboard pass per phase.

## 10. Stimulus controllers (planned)

| Controller | Purpose | Phase |
|---|---|---|
| `toast` | Auto-dismiss notice toasts (paused while hovered or focused), Dismiss button | P1 (4c) |
| `modal` | Open and close `<dialog>`, backdrop close, focus back to the trigger | P1 (4c) |
| `confirm` | Answer `data-turbo-confirm` with the confirmation dialog through `Turbo.config.forms.confirm` | P1 (4c) |
| `theme` | Site-wide light/dark toggle, writes the `theme` cookie | P1 (3a) |
| `drawer` | Mobile navigation drawer: open/close, focus, Escape, backdrop, scroll lock | P1 (3a) |
| `smooth-scroll` | Smooth scrolling to in-page anchors and the skip link | P1 (3a) |
| `sticky-header` | Header shadow and background once the page scrolls | P1 (3a) |
| `reveal` | Fade content up as it scrolls into view, once | P1 (3a) |
| `sidebar` | Collapse the desktop app sidebar to an icon rail, writes the `sidebar` cookie | P1 (3b) |
| `dropdown` | Close a `<details>` dropdown on Escape (focus back to the summary), outside click or item choice | P1 (4a) |
| `enquiry-form` | Record form render time for the spam check; character counter | P2 |
| `kanban` | Drag and drop between lead stages, posts stage change | P3 |
| `line-items` | Add/remove proposal and invoice lines, live totals preview (server recalculates) | P3 |
| `timer` | Running time display for the active time entry | P4 |
| `direct-upload` | Upload progress | P4 |
| `chat` | Scroll to newest message, mark read | P5 |
| `copy` | Copy invitation link or reference | P3 |

The `hello_controller.js` placeholder was removed in 4a.
