# Feature: Display components and styleguide

**From build-plan:** feature 4a
**Build attempt:** 1
**Branch:** feature/display-components-and-styleguide
**Status:** verified

## Goal

Build the display half of P1-13: the ERB partial components that later screens
render, a styleguide page to check them in both themes, and the removal of the
`hello_controller.js` placeholder. The form builder is 4b. Toast, modal and the
confirm dialog are 4c, so P1-13 is ticked only when 4c completes.

## Design reference

- **`docs/design-system.md`:**
  - §7: the component table, plus the rules that components never query the
    database and work without JavaScript where possible
  - §8: the status colour mapping
  - §9: the accessibility checklist
  - §10: the Stimulus controllers
- **ADR-006 (`docs/decisions.md`):** components are ERB partials in
  `app/views/components/` with strict locals.
- **Existing styles:** `app/assets/tailwind/application.css` (daisyUI themes,
  sidebar styles) and `IconHelper` (line icons, `sidebar_link_to`).

## In scope

Every component file starts with a strict locals declaration
(`<%# locals: (...) -%>`). Text is passed as plain strings and rendered with
ERB escaping. No component calls `html_safe` or `raw` on a local.

- **`components/_button`**
  - Locals: `label:`, `variant: "primary"` (primary, secondary, ghost, outline,
    error), `size: "md"` (sm, md, lg), `href: nil`, `type: "button"`,
    `icon: nil`, `**attributes`.
  - With `href` it renders a link (`link_to`). Otherwise it renders a
    `<button>` with the given `type`.
  - `**attributes` passes extra HTML attributes through, such as `data` and
    `aria`. Any `class` given there is added to the component's classes, not
    swapped for them.
  - An unknown variant or size raises `KeyError`.
- **`components/_card`**
  - Locals: `title: nil`. The body comes from the block, through `yield`.
  - Uses the `card` and `card-body` classes on the app surface colour, with a
    border.
  - The title is an `h2`.
- **`components/_badge`**
  - Locals: `label:`, `variant: "neutral"` (neutral, info, success, warning,
    error).
- **`components/_status_badge`** and the **`status_badge(status)`** helper, in a
  new `StatusBadgeHelper`.
  - The helper maps a status string or symbol to the §8 group and badge class.
  - The label is the humanised status, for example `in_progress` becomes
    "In progress". The label is always shown, so colour never carries meaning
    alone.
  - An unmapped status raises `KeyError`. Later features add their statuses to
    the map.
- **`components/_alert`**
  - Locals: `message:`, `variant: "info"` (info, success, warning, error),
    `title: nil`.
  - Error alerts use `role="alert"`. The other variants use `role="status"`.
  - Each variant shows a decorative icon.
- **`components/_breadcrumbs`**
  - Locals: `items:`, an array of `[label, path]` pairs.
  - Renders `<nav aria-label="Breadcrumb">` around an ordered list.
  - The last item is plain text with `aria-current="page"`. Every other item is
    a link.
- **`components/_dropdown`**, plus a new `dropdown` Stimulus controller.
  - Locals: `label:`, `items:` (`[label, path]` pairs), `align: "end"` (start
    or end).
  - Built on native `<details>` and `<summary>`, so it opens and closes with the
    mouse, Enter and Space without JavaScript.
  - The menu is a plain list of links (the disclosure pattern), not
    `role="menu"`.
  - The controller adds three behaviours:
    - Escape closes the open dropdown and returns focus to the summary.
    - A click outside closes it.
    - Choosing an item closes it.
- **`components/_sidebar_nav`**
  - Locals: `groups:` and `current: nil`.
  - `groups` is an array of `[heading_or_nil, [[label, path, icon], ...]]`.
  - `current` is the label of the active item. The caller passes it, because a
    nested page such as a lead detail still belongs to "Leads / CRM".
  - Renders each heading as a `sidebar-label` and each item with the existing
    `sidebar_link_to`, so the collapsed icon rail keeps working.
  - The dev layout preview switches to this component instead of its inline
    loop.
- **`components/_empty_state`**
  - Locals: `icon:`, `title:`, `message:`, `action_label: nil`,
    `action_path: nil`.
  - The title is an `h2`. A primary link button is shown only when both action
    locals are given.
- **`components/_loading`**
  - Locals: `label: "Loading"`, `size: "md"`.
  - A daisyUI spinner marked `aria-hidden`, inside `role="status"`, with the
    label in screen-reader text.
  - Turbo Frames: Turbo already sets `aria-busy="true"` and `busy` on a frame
    while it loads, so no extra JavaScript is added. The styleguide notes this.
- **Icons:** add the icons these components need to `IconHelper::ICONS`
  (info, success, warning, error and chevron-down), drawn in the existing
  24px stroked style.
- **Styleguide at `GET /admin/styleguide`**
  - `Admin::StyleguidesController#show`, routed as
    `namespace :admin { resource :styleguide, only: :show }`. The route is drawn
    only when `Rails.env.local?`, the same guard as `/dev/layouts`.
  - Renders in the `admin` layout. The sidebar uses `_sidebar_nav` with sample
    groups.
  - One `h1`, then one `h2` section per component, each with an `id`, and a
    link list at the top that jumps to each section.
  - Every variant and size is shown with fixed sample data. The top-bar theme
    toggle checks both themes.
- **Remove** `app/javascript/controllers/hello_controller.js`. Nothing
  references it.
- **Docs:**
  - `docs/design-system.md` §7: name the styleguide's local-only status and
    record the sidebar navigation as built on `sidebar-link`.
  - `docs/design-system.md` §10: add the `dropdown` controller (P1, 4a).

## Out of scope

- **4b:** the form builder, field component, select, textarea, checkbox and
  toggle.
- **4c:** toast, modal and confirm, their controllers, and the change that turns
  the flash partial into toasts.
- **Feature 6:** admin-only access to the styleguide. No authentication exists
  yet, so the route stays local-only. Feature 6 moves the controller under
  `Admin::BaseController`.
- **Later phases:** tabs, tables, pagination, currency and every other P3–P5
  component in §7.
- **Ticking P1-13 in `docs/project-plan.md`:** that waits for 4c.
- **New gems and npm pins.** None are needed.

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`.
Build all the steps in order. Run the focused specs after each step and
`bin/ci` once at the end, then present one review packet. `/complete` makes
the only commit.

## Build steps

- [x] 1. **Button, card, badge and status badge.**
  - Add the four partials, `StatusBadgeHelper`, and the icons the alert step
    will need.
  - Done when the helper spec covers every §8 example status, humanised labels
    and the `KeyError` for an unknown status. Component view specs cover:
    - a link button versus a `<button>` with the given `type`
    - variant and size classes
    - merging an extra `class`
    - a card with a title and block body
    - a badge's variant class
    - all of them passing
- [x] 2. **Alert, breadcrumbs, empty state and loading.**
  - Add the four partials.
  - Done when view specs cover:
    - `role="alert"` for errors and `role="status"` for the other variants
    - breadcrumb `aria-label`, the links, and the final item having
      `aria-current="page"` with no link
    - the empty-state action shown only when both action locals are given
    - loading's `role="status"` with its screen-reader label
    - all of them passing
- [x] 3. **Sidebar navigation.**
  - Add `_sidebar_nav` and switch `app/views/dev/layout_previews/show.html.erb`
    to it.
  - Done when a view spec shows headings rendered, every item rendered with
    `sidebar_link_to`, and only the `current` item having
    `aria-current="page"`. `spec/system/app_layout_spec.rb` (drawer and
    collapse rail) and `spec/requests/dev/layout_previews_spec.rb` still pass.
- [x] 4. **Dropdown.**
  - Add `_dropdown` and `dropdown_controller.js`, and delete
    `hello_controller.js`.
  - Done when a system spec shows all of these:
    - the summary opens the dropdown from the keyboard
    - Escape closes it and focus returns to the summary
    - a click outside closes it
    - its links are reachable
  - The browser console has no Stimulus errors.
- [x] 5. **Styleguide page and docs.**
  - Add the route, controller and view, with every component section, then
    update `docs/design-system.md`.
  - First check in the browser that a loading Turbo Frame gets `aria-busy`. If
    it doesn't, stop and revise the spec. Don't add a workaround.
  - Done when:
    - a request spec shows `GET /admin/styleguide` returns 200 with one `h1`
      and a section heading for every component
    - a system spec shows the page renders in both themes, through the top-bar
      toggle, with no console errors
    - `bin/ci` passes

## Files / areas

- **New components:** `app/views/components/_button.html.erb`, `_card`,
  `_badge`, `_status_badge`, `_alert`, `_breadcrumbs`, `_dropdown`,
  `_sidebar_nav`, `_empty_state` and `_loading`.
- **Helpers:** `app/helpers/status_badge_helper.rb` (new) and
  `app/helpers/icon_helper.rb` (new icons).
- **JavaScript:** `app/javascript/controllers/dropdown_controller.js` (new) and
  `hello_controller.js` (deleted). Both are picked up by
  `eagerLoadControllersFrom`, so no importmap change is needed.
- **Styleguide:** `config/routes.rb`,
  `app/controllers/admin/styleguides_controller.rb` and
  `app/views/admin/styleguides/show.html.erb`.
- **Dev preview:** `app/views/dev/layout_previews/show.html.erb`.
- **Styles:** `app/assets/tailwind/application.css`, only if a component needs
  a style that utilities can't express.
- **Docs:** `docs/design-system.md`.
- **Specs:**
  - `spec/helpers/status_badge_helper_spec.rb`
  - `spec/views/components/*_spec.rb`
  - `spec/requests/admin/styleguides_spec.rb`
  - `spec/system/components_spec.rb` (dropdown, styleguide themes)

## Data / contracts

- **No persisted data, no new gems, no new pins.**
- **Status map**, keyed by status string, from §8:

  | Group | Badge classes | Statuses |
  |---|---|---|
  | Neutral | `badge-ghost` | draft, pending, todo, new |
  | In progress | `badge-info` | in_progress, contacted, sent, under_review, planning |
  | Needs attention | `badge-warning` | submitted, awaiting_client, awaiting_approval, changes_requested, overdue, blocked, on_hold, quoted |
  | Done | `badge-success` | approved, completed, paid, accepted, won, active |
  | Negative | `badge-error` | rejected, lost, failed, voided, cancelled |
  | Partial | `badge-outline badge-info` | partially_paid, partially_refunded |

- **Route:** `admin_styleguide_path` → `/admin/styleguide`, drawn only in
  development and test.

## Testing

- Helper spec (logic) and component view specs: rendered roles, ARIA
  attributes and links.
- One request spec for the styleguide.
- System specs (`bundle exec rspec spec/system`) for:
  - dropdown keyboard and outside-click behaviour
  - the styleguide in both themes
- Existing layout specs must keep passing.
- Final gate: `bin/ci`. Live visual evidence on the running dev server is
  gathered during implement when the user's server is available. It isn't
  claimed otherwise.

## Notes for the AI

- Strict locals use Rails 8.1's `<%# locals: (...) -%>` magic comment. A
  default with `**attributes` is allowed there.
- **Styles:**
  - Follow the coding standard of no inline `style` attributes in new
    components. Use Tailwind's CSS variable syntax instead, for example
    `bg-(--app-surface)`.
  - The existing layouts keep their current inline styles. Changing them is out
    of scope.
- **Contrast:** keep the light theme's AA colours from the theme. Don't
  hard-code colours in components.
- Touch targets must be at least 24×24 CSS pixels. Focus outlines already come
  from the base layer.
- **Dropdown controller:**
  - Listen for document clicks and Escape only while the dropdown is open.
  - Remove the listeners on close and on `disconnect`.
  - Respect the existing drawer: don't stop click events from propagating.
- `Admin::StyleguidesController` inherits from `ApplicationController` for now.
  Add a comment that feature 6 moves it under `Admin::BaseController` and makes
  it admin-only.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":12418,"specSha256":"df23060a216331b198b1b7472886ed857e0bda0e6355fb09c8205bdcf2188aaa","branch":"refs/heads/feature/display-components-and-styleguide","head":"061282e9e26bdbdcaf58cf6b71a0a79f30d88ea2","baseRef":"refs/heads/main","baseCommit":"061282e9e26bdbdcaf58cf6b71a0a79f30d88ea2","sourceTree":"1782eb3abd24f0e57181c0c3aa7b3ed8c8c12499","landing":"local-merge","absentOptional":[]} -->

## Try it now

1. Open http://localhost:3000/admin/styleguide and use the links at the top to jump between sections.
2. Click **Actions** in the Dropdown section, then press Escape. The menu closes and focus goes back to the **Actions** button. Open it again and click anywhere else on the page to close it.
3. Click the moon icon in the top bar. Every section switches to dark mode, and the neutral and draft badges keep a visible edge.
