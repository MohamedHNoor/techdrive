# Design System

Tailwind CSS v4 (CSS-first configuration) and daisyUI 5 themes, layouts and
reusable components for TechDrive. Source: PRD §20. Decisions: ADR-006
(ERB partial components), ADR-019 (self-hosted fonts).

## 1. Current setup (inspected)

- `tailwindcss-rails` 4.6 builds `app/assets/tailwind/application.css` into
  `app/assets/builds/tailwind.css` (`bin/rails tailwindcss:build`, or
  `tailwindcss:watch` through `bin/dev`).
- daisyUI 5.7.50 is vendored as `app/assets/tailwind/daisyui.mjs` and
  `daisyui-theme.mjs` and loaded with `@plugin`. No Node toolchain is needed.
- There is no `tailwind.config.js`; all configuration lives in CSS (PRD §28.6).

## 2. Brand tokens

TechDrive V2, "Volt" (2026-12-05): ink surfaces, one volt accent, a signal
blue and an amber for status. The design reference is the V2 page of the
"TechDrive modern app design" canvas; `design.md` summarises the system.

| Token | Hex | Use |
|---|---|---|
| Ink | `#0A0D12` | app background, public header, heroes, footer; text on light |
| Graphite | `#11151C` / `#191E27` | raised surfaces and panels on ink |
| Fog | `#EDF0F4` | text on ink |
| Paper | `#F5F6F8` | public content bands (white `#FFFFFF` alternates) |
| Volt | `#D2FF3C` | the accent: fills with ink text, never text on light |
| Signal | `#2B63F5` | in progress (`#8AB0FF` as text on ink) |
| Amber | `#FF7A1A` | needs attention (`#FFB070` as text on ink) |

They are also Tailwind theme colours for the rare cases where a daisyUI
semantic colour does not fit:

```css
@theme {
  --color-brand-ink: #0A0D12;
  --color-brand-graphite: #191E27;
  --color-brand-fog: #EDF0F4;
  --color-brand-volt: #D2FF3C;
  --color-brand-signal: #2B63F5;
  --color-brand-amber: #FF7A1A;

  --font-heading: "Bricolage Grotesque", ui-sans-serif, system-ui, sans-serif;
  --font-sans: "Geist", ui-sans-serif, system-ui, sans-serif;
  --font-mono: "Geist Mono", ui-monospace, SFMono-Regular, monospace;
}
```

Use daisyUI semantic classes (`bg-base-100`, `text-primary`, `btn-primary`)
everywhere else, so colours come from the theme tokens rather than per-page
classes (PRD §28.7). The public site has its own scoped tokens in
`public-site.css` (`html:has(> body.lp-site)`).

## 3. Contrast analysis (WCAG 2.2 AA)

AA needs 4.5:1 for normal text and 3:1 for large text and UI boundaries.

| Pair | Ratio | Verdict |
|---|---|---|
| Fog on Ink | 17.02 | pass |
| Fog on Graphite `#191E27` | 14.62 | pass |
| Ink on Volt (buttons, close band) | 16.78 | pass |
| Volt on Ink (small text) | 16.78 | pass |
| Muted `#98A2B3` on Ink | 7.56 | pass |
| Meta `#7C8597` on Ink / `#191E27` | 5.24 / 4.50 | pass |
| White on Signal `#2B63F5` | 4.99 | pass |
| Ink on Amber `#FF7A1A` | 7.46 | pass |
| Field edge `#6B7486` on `#191E27` | 3.56 | pass (3:1, UI) |
| Ink-2 `#3A4250` on Volt | 8.73 | pass |
| Muted `#5A6373` on Paper / white | 5.60 / 6.06 | pass |
| **Volt on white** | **1.1** | **fail: never text on light** |

Consequences:

- Volt fills carry ink text; on light bands volt is a fill or a decoration,
  never a text colour. Focus rings are ink on light bands and volt on ink.
- Signal `#2F6BFF` measured 4.499 with white, a hair under AA, so the theme
  uses `#2B63F5`.

## 4. Themes

Two custom daisyUI themes. `techdrive-dark` (the name is internal; the specs and
every layout refer to it) is the default everywhere; `techdrive-portal` is the
client portal's light canvas.

```css
@plugin "./daisyui-theme.mjs" {
  name: "techdrive-dark";
  default: true;
  prefersdark: false;
  color-scheme: dark;

  --color-base-100: #0A0D12;          /* Ink */
  --color-base-200: #11151C;          /* Graphite */
  --color-base-300: #191E27;          /* Graphite, raised */
  --color-base-content: #EDF0F4;      /* Fog */
  --color-primary: #D2FF3C;           /* Volt */
  --color-primary-content: #0A0D12;
  --color-secondary: #2B63F5;         /* Signal */
  --color-secondary-content: #FFFFFF;
  --color-accent: #FF7A1A;            /* Amber */
  --color-accent-content: #0A0D12;
  --color-neutral: #272D39;
  --color-neutral-content: #EDF0F4;
  --color-info: #8AB0FF;
  --color-info-content: #0A0D12;
  --color-success: #D2FF3C;
  --color-success-content: #0A0D12;
  --color-warning: #FFB070;
  --color-warning-content: #0A0D12;
  --color-error: #F87171;
  --color-error-content: #0A0D12;

  --radius-selector: 0.5rem;
  --radius-field: 0.625rem;
  --radius-box: 1rem;
  --size-selector: 0.25rem;
  --size-field: 0.25rem;
  --border: 1px;
  --depth: 0;
  --noise: 0;
}
```

`techdrive-portal` is light: base-100 white, base-200 paper `#F5F6F8`, base-300
`#E2E5EA`, ink `#0A0D12` text and an ink primary with fog text, signal
secondary, volt accent, and darker states (info `#1D4FD8`, success `#4A6600`,
warning `#A8430A`, error `#B42318`, each with white text). The token block
restates the surfaces, text, lines, focus ring (signal) and states for it under
`[data-theme="techdrive-portal"]`.

Every layout renders `<html data-theme="techdrive-dark">`, with no theme toggle.
The portal layout sets `data-theme="techdrive-portal"` on `<body>`, so a Turbo
visit (which keeps `<html>` but swaps `<body>`) changes it; the portal sidebar
carries `data-theme="techdrive-dark"` and stays ink, like the artboard. Admin,
sign-in, account (for staff) and MFA stay dark. The public
site keeps that attribute but restyles itself from its body
(`html:has(> body.lp-site)` in `public-site.css`): ink header, heroes and
footer around paper and white bands, and a volt closing band. Nothing layout-
specific may live on `<html>` itself, because Turbo keeps that element (it
only updates `lang`) when a visit crosses layouts. Every theme colour/content pair passes AA for normal text;
`spec/design/theme_contrast_spec.rb` re-measures them, so any change to these
values must be re-measured.

## 5. Typography

| Use | Font | Tailwind | Notes |
|---|---|---|---|
| Headings | Bricolage Grotesque (variable, weight 200-800, optical size) | `font-heading` | 700, tracking about -0.04em |
| Body, forms, tables, wordmark | Geist (variable, 100-900) | `font-sans` (default) | the `techdrive` wordmark is Geist 650 |
| IDs, labels, timestamps, codes | Geist Mono (variable, 100-900) | `font-mono` | `tabular-nums` for amounts |

Fonts are self-hosted `woff2` files in `app/assets/fonts/` (SIL Open Font
License, licence texts alongside), declared once in `application.css` with
`font-display: swap`. They are the Latin subsets from Fontsource 5.3.0;
Bricolage uses the file with the optical-size axis so headings tighten as
they grow. The `url("/<file>.woff2")` logical paths are rewritten by Propshaft
to digested asset paths.

Type scale: page title `text-3xl` (app) / `--text-display` (public hero),
section title `--text-section`, card title `text-lg` to `--text-title`, body
`text-base`, meta `text-sm`. Line length capped at `max-w-prose` for long text.

## 6. Layouts

All layouts share a `shared/_head` partial (meta, CSP nonce, assets, favicons)
and a `shared/_flash` region rendered as toasts.

### 6.1 `public` (dark)
- Sticky header (V2): one ink bar with the logo, primary navigation from
  `navigation_links` (header), a "Sign in" link for signed-out visitors and
  the contact link as the volt button. Below `lg`, navigation collapses into a drawer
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
- Logo (V2): the road-T mark, a T whose crossbar is a horizon and whose stem
  is a road with lane markings, on a volt tile, plus the lowercase
  `techdrive` wordmark in Geist 650, in `layouts/shared/_logo` (inline SVG; the
  tile is `fill-primary`, the glyph `fill-primary-content`). The app icons in
  `public/` are drawn from the same geometry.
- `<main id="main">` with a "Skip to content" link as the first focusable
  element.
- Footer (owner decision, 2026-12-07): one row on ink, the copyright line
  beside "Terms of service", "Privacy" and "Cookies". The three links always
  show; a legal page without published wording answers with a short "being
  written" notice. No logo, columns, or sign in. Sign in (or Sign out) sits in
  the header bar and at the end of the mobile drawer. Phone, address and social
  links feed the home page's JSON-LD only.
- Home page (V2, 2026-12-05): a fixed design in `public/pages/home` (its
  copy lives in the template; the home `Page` record supplies only SEO, and
  admin says so). Ink hero with the example live-projects panel and route
  tracks, the "How we work" route, the services bento built from published
  services, the client-portal band and the volt close. The interactive demo
  was removed.
- Hero sections on supporting pages (PRD §4.2): ink band on a faint grid,
  headline, subheading and CTAs left-aligned
  (`public/pages/_demo`) with clearly labelled example data, shown at every
  width. A non-homepage hero with a media asset falls back to a framed image.
  **That fallback image appears on desktop only (`lg`, 1024px and up)**; on mobile
  and tablet the hero is text, buttons and the facts row. Render it so small
  screens never download it: a `<picture>` whose only source has
  `media="(min-width: 1024px)"` and a tiny placeholder `img`, or render the
  element only inside an `lg`-only container with `loading="lazy"`. The image
  is a content asset supplied by the agency (OD-13).

### 6.2 `auth` (dark)
Centered card for sign-in, password reset, invitation acceptance and MFA
challenge. Logo and no navigation. Page `--app-bg` with a faint grid that
fades toward the edges (`.auth-grid`), card `--app-surface` with a 22px
radius and a deep shadow (`.auth-card`). Built in feature 3b.

### 6.3 `admin` (dark)
- Shared app shell (`layouts/shared/_app_shell`, built in feature 3b): a dark
  sidebar (`--sidebar-*` tokens), sticky from `lg`, and
  below `lg` a drawer from the left driven by the same `drawer` Stimulus
  controller as the public menu (close button, backdrop, Escape, focus return,
  scroll lock, reduced-motion aware). Top bar: menu button below `lg`,
  `content_for(:page_title)` (falls back to the area name), the account link
  and sign out. Sidebar items come from `content_for(:sidebar)`, built with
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
  unread count (19b; admin only, before Sign out, through
  `content_for(:top_bar_actions)` in `layouts/admin`, with the signed
  `turbo_stream_from Current.user, :notifications` that keeps it live), user
  menu (profile, sessions, sign out).
- Content area: breadcrumbs, page header with primary action, content.

### 6.4 `portal` (dark)
Same drawer pattern with a shorter sidebar: Dashboard, Projects, Messages,
Proposals, Invoices (billing users), Organisation (owners), Profile. If the
user belongs to several organisations, an organisation switcher filters the
dashboard (UI filter only; see `authorization.md` §1.5).

### 6.5 `mailer`
Table-based responsive HTML email layout with inline styles generated from a
small set of brand values (no Tailwind in email), plus a plain-text layout
(PRD §14.3). Built in feature 3b: max 600px, a lowercase `techdrive` text
wordmark in ink (no images), a white card on paper `#F5F6F8`, and the footer
"TechDrive · Digital products. Built to perform." in both parts.

### 6.6 Theme across layouts
Every layout renders the same `techdrive-dark` theme on `<html>`, so Turbo visits
between layouts need no theme sync (Turbo keeps the existing `<html>` element
across visits). The portal's light canvas rides on `<body>`, which Turbo
replaces on every visit. Flash toasts sit below the headers (`top-18`,
`z-25`), under drawers and backdrops.

### 6.7 Sign-in and dashboards
The auth layout is an ink page with a top bar (logo, "Back to website") and
the card centred over a faint grid; headings use `.auth-title` (Bricolage 700,
34px). Sign-in reads "Welcome back", offers a show-password button
(`password_field ..., revealable: true`, the `password-visibility`
controller), puts "Forgot password?" above a full-width volt "Sign in", and
"New to TechDrive? Get in touch" (a mail link) under the card.

The app sidebar follows the Admin artboard: ink with a rule on its right,
15px links 42px tall with 18px icons, muted text, the current item on
graphite in white 600. It ends with the signed-in person (initials, name, and
their role or client organisation), linking to their account; admin adds a
"Staff" tag beside the logo. The admin lists Dashboard, then the design's
delivery screens, in order: Delivery board, Enquiries, Projects, Clients, and
Time and reports. Those not built yet are dimmed and tagged "Soon", not links
(`sidebar_nav` items with no path, `IconHelper#sidebar_soon_item`). Enquiries
(the design's "New enquiries", feature 16a) is a link, shown only to people
who may read leads. Team (the staff screens) and Settings follow. The website content screens (Pages,
Services, FAQs, Navigation, Media) were removed on 2026-12-05.

Dashboards open with `.dash-head`: a mono date eyebrow (admin), a large
greeting ("Afternoon, Sam") and a lede. The admin dashboard (feature 23) shows
the signed-in person's work queues as `.dash-stats` link tiles (a `.dash-stat`
link holding `.dash-stat-label` then `.dash-stat-count`, so its name is the
label and count): new enquiries, qualified leads, pending proposals (lead
managers only) and follow-ups due. Below them, a `.dash-panel` titled "Recent
activity" holds the latest 10 entries on leads they can open, each linking its
lead. The portal's empty state sits in a `.dash-panel` titled "Projects and
requests".

## 7. Components

Implemented as ERB partials in `app/views/components/` with strict locals
(ADR-006). View specs cover each partial. System specs drive them on real
admin screens; components no screen uses yet (dropdown, modal) are placed on
the admin dashboard by `inject_component` (`spec/support`). The styleguide
page and layout previews were removed with the old pages (2026-12-05).

| Component | Partial / helper | Built on | Phase |
|---|---|---|---|
| Button / link button | `components/_button` | `btn`, variants primary, secondary, ghost, outline, error; sizes | P1 |
| Card | `components/_card` | `card`, `card-body` | P1 |
| Badge | `components/_badge` | `badge` | P1 |
| Status indicator | `components/_status_badge` + `status_badge(record)` helper | badge colour mapping per status (table in §8) | P1 |
| Form field (label, input, hint, error) | `components/_field` used by a custom `TechDriveFormBuilder` | `fieldset`, `input`, `label` | P1 |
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
| Tabs | `components/_tabs` (`label:`, `items:` as `[label, href]` pairs, `current:`) | `tabs tabs-border` of links in a labelled `<nav>`; the current tab has `tab-active` and `aria-current="page"`. Each tab is its own URL and works without JavaScript, so this is not the ARIA tab pattern (`role="tablist"`), which needs panels and arrow-key handling | P3 (17a) |
| Table (responsive) | `components/_table` (`caption:`, `rows:`, `columns:`) | `table`; stacked card list below `md` (§7.1) | P3 (17a) |
| Pagination | `components/_pagination` (`pagy:`, `label:`) from a Pagy offset object (ADR-020) | `join` of `btn` items in a labelled `<nav>`: Previous and Next links (`rel`, from Pagy's `page_url`, so filters carry over) or `aria-disabled` spans at the ends, and "Page N of M"; nothing renders for one page | P3 (18) |
| Kanban column and card | `components/_kanban_column` (`id:`, `title:`, `stage:`, `count:`, `noun:`, `empty_text:`) and `components/_kanban_card` (`draggable:`, default true; false for a card that can't move, such as a converted lead, 23), with the `kanban` Stimulus controller | a labelled `section` per stage with a count badge and an ordered list of `card card-sm` items; HTML5 drag and drop highlights the target column (`data-kanban-over:` variant) and submits the card's own stage form; each card's stage `<select>` and Move button are the keyboard and no-JavaScript alternative | P3 (19a) |
| Currency display | `money(cents, currency)` helper + `components/_amount` (`cents:`, `currency:`) | a `font-mono tabular-nums whitespace-nowrap` span that always shows the currency code (`NZD 1,250.00`, `-NZD 200.00`); `money` raises on non-Integer cents or an unknown code | P3 (21a) |
| File upload | `components/_file_upload` + Active Storage direct upload | `file-input`, progress, type and size hints | P4 |
| Timeline (activity) | `components/_timeline` (`label:`, `items:` as `{ icon:, title:, meta:, time:, body: }`, with an optional `link: { text:, href: }` before the title, 23) | `timeline timeline-vertical timeline-compact` on a labelled `<ol>`, each `<li>` with `[--timeline-row-start:0.5rem]` to put the icon at the top (daisyUI allows one modifier: adding `timeline-snap-icon` gives the empty start column half the width, 23); every value escaped, the body kept in `whitespace-pre-line`; callers order the items and show the empty state | P3 (18) |
| Notification bell | `components/_notification_bell` (`count:` only, so `Notifications::Notifier` can render it outside a request) | a `btn-ghost btn-square` link to `/admin/notifications` with id `notification_bell`, the `bell` icon and an `indicator` `badge badge-primary` with the unread count ("99+" above 99, hidden from assistive technology); the accessible name is "Notifications" or "Notifications, N unread". Replaced over Turbo Streams after each delivery and mark as read | P3 (19b) |
| Progress | `components/_progress` | `progress` with label | P4 |
| Chat message list | `components/_message` | `chat` | P5 |

`TechDriveFormBuilder` (`app/form_builders/`) is the default builder for every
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
every list page that uses it gets the mobile presentation automatically (PRD
§20.5). Each column is `{ label:, cell: ->(row) { ... } }` and exactly one has
`primary: true`: it is the row header (`<th scope="row">`) in the table and
the card title below `md`. The table has a visually hidden `<caption>`, and the
card list carries the caption as its `aria-label`. Cells return escaped text or
HTML the caller built (links, badges); the component adds no `html_safe`, runs
no queries, and renders only rows, so callers show `components/_empty_state`
for an empty list. Both forms are in the page and CSS shows one, so request
specs scope their selectors to `table` or the `ul`. The client list (17a) is
the first user; the earlier enquiry, team and email-log card lists stay as
they are.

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
| Neutral / not started | `badge-ghost` | draft, pending, todo, new, deactivated (staff accounts), queued (emails), inactive and archived (client organisations), expired (proposals) |
| In progress | `badge-info` | in_progress, contacted, qualified, proposal_sent and negotiation (leads), sent (also emails handed to Resend), viewed (proposals), under_review, planning, invited (staff accounts) |
| Needs attention | `badge-warning` | submitted, awaiting_client, awaiting_approval, changes_requested, overdue, blocked, on_hold, quoted |
| Positive / done | `badge-success` | approved, completed, paid, accepted, won, active, delivered (emails) |
| Negative | `badge-error` | rejected, lost, failed, voided, cancelled, bounced and complained (emails) |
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
| `kanban` | Drag and drop between lead stages: sets the dropped card's stage `<select>` and submits its form, so the server answer is the same as the keyboard path; a drop on the card's own column does nothing | P3 (19a) |
| `line-items` | Add/remove proposal and invoice lines, live totals preview (server recalculates) | P3 |
| `milestones` | Add/remove proposal milestones, switch between percentage and fixed amount, show or hide the schedule with the billing model, live amount and running-sum preview from the `line-items` total (server recalculates, ADR-031) | P3 |
| `timer` | Running time display for the active time entry | P4 |
| `direct-upload` | Upload progress | P4 |
| `chat` | Scroll to newest message, mark read | P5 |
| `copy` | Copy invitation link or reference | P3 |

The `hello_controller.js` placeholder was removed in 4a.
