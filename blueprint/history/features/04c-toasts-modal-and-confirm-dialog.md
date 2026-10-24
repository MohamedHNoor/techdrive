# Feature: Toasts, modal and confirm dialog

**From build-plan:** feature 4c
**Build attempt:** 1
**Branch:** feature/toasts-modal-and-confirm-dialog
**Status:** verified

## Goal

Finish P1-13 with the interactive components and their Stimulus controllers:

- flash toasts that dismiss themselves
- a modal on native `<dialog>`
- a confirmation dialog that replaces the browser's `confirm()` for
  `data-turbo-confirm`

This completes build-plan item 4.

## Design reference

- **`docs/design-system.md`:**
  - §7 rows:
    - **Toast:** `components/_toast` plus a `toast` controller. Dismisses
      itself, except errors. Announced politely.
    - **Modal:** `components/_modal` plus a `modal` controller. Native
      `<dialog>`; focus returns to the trigger on close.
    - **Confirmation dialog:** `components/_confirm` plus a Turbo
      `data-turbo-confirm` override using `<dialog>`.
  - §9: modals trap focus, close on Escape, and return focus to the trigger.
    Motion respects `prefers-reduced-motion`.
  - §10: the `toast`, `modal` and `confirm` controllers.
- **Repository:**
  - `layouts/shared/_flash` today renders daisyUI toasts at `top-18 z-25`,
    with `role="status"` for notices and `role="alert"` for alerts.
  - `public`, `auth` and `_app_shell` render it.
  - The styleguide at `/admin/styleguide` (local only) has the components from
    4a and 4b.
- **Turbo 8.0.23** (vendored in turbo-rails 2.0.23):
  - `Turbo.config.forms.confirm = (message, formElement, submitter) => Promise<boolean>`
    replaces `confirm()`. The old `Turbo.setConfirmMethod` is deprecated.
  - Links with `data-turbo-confirm` are turned into hidden forms first, so
    links and forms go through the same hook.

## In scope

- **Toasts.**
  - **`components/_toast`**
    - Locals: `message:`, `type: "notice"` (notice or alert).
    - A notice is `role="status"`, styled `alert-success`. An alert is
      `role="alert"`, styled `alert-error`.
    - Each toast has the matching icon, the message as escaped text, and a
      close button labelled "Dismiss".
  - **`layouts/shared/_flash`** keeps its fixed container and position, and
    renders one `_toast` per present notice or alert. The existing view spec is
    updated, and it still covers roles, escaping and the empty state.
  - **`toast` controller:**
    - A notice removes itself after a delay. The delay is a controller value
      defaulting to 5000 ms.
    - The timer pauses while the toast is hovered or holds focus, and restarts
      when it isn't.
    - An alert never removes itself.
    - The Dismiss button removes any toast at once.
    - Removal fades out over 200 ms, or instantly under
      `prefers-reduced-motion`.
- **Modal.**
  - **`components/_modal`**
    - Locals: `id:`, `title:`, `trigger_label:`, `trigger_variant: "primary"`.
      The body comes from the block.
    - Renders a wrapper with `data-controller="modal"`, a trigger built with
      `components/_button` (`aria-haspopup="dialog"`), and
      `<dialog id class="modal" aria-labelledby="<id>_title">`.
    - The dialog contains a `modal-box` with an `h2` title, a close button
      labelled "Close", and the body.
  - **`modal` controller:**
    - `open` calls `showModal()`. The browser keeps the rest of the page inert
      and keeps focus inside the dialog.
    - `close` closes it.
    - A click on the backdrop, outside `modal-box`, closes it.
    - Escape closes it through the dialog's native `cancel`.
    - On every close, focus returns to the trigger.
    - daisyUI's `:root:has(.modal[open])` already locks page scroll, so no
      scroll lock code is added.
- **Confirmation dialog.**
  - **`components/_confirm`**
    - One `<dialog id="confirm-dialog" class="modal" role="alertdialog">`,
      labelled by its title ("Are you sure?") and described by its message
      paragraph.
    - Buttons: Cancel (ghost) and Confirm (error variant).
    - Rendered once in each layout that renders the flash: `public`, `auth`
      and `_app_shell`.
  - **`confirm` controller**, on that dialog. On connect it sets
    `Turbo.config.forms.confirm` to its own `ask(message, form, submitter)`,
    which returns a Promise:
    - The message is set with `textContent`, so it's never parsed as HTML.
    - The Confirm button's text comes from the submitter's or form's
      `data-confirm-button` attribute when present, otherwise "Confirm".
    - Opening calls `showModal()` and puts focus on Cancel. Cancel is the safe
      default for destructive actions.
    - Confirm resolves `true`. Cancel, Escape or a backdrop click resolve
      `false`.
    - Afterwards, focus returns to the element that was focused before the
      dialog opened, which is the clicked button or link.
    - Turbo submits the form only on `true`.
    - On disconnect it puts back the confirm method that was set before.
    - If the dialog is missing from a page, Turbo falls back to its default
      `confirm()`. Nothing else changes.
- **Styleguide** (local only). New sections: "Toasts", "Modal" and "Confirm
  dialog".
  - **Toasts:** a link to `/admin/styleguide?demo=toasts`, which sets
    `flash.now` with a sample notice and alert, so both real toasts show. A
    static example of each type sits in the section, without the auto-dismiss
    controller.
  - **Modal:** one modal with sample text and a "Got it" button that closes it.
  - **Confirm dialog:** a GET form with `data-turbo-confirm` and
    `data-confirm-button="Archive"` that submits `demo=confirmed`. Confirming
    reloads the page with `flash.now[:notice] = "Action confirmed."`.
  - `show` accepts only the `demo` values `toasts` and `confirmed`. Any other
    value is ignored.
- **Docs:**
  - `docs/design-system.md` §7 and §10: record the Turbo hook, the toast delay
    and pause rule, and the `data-confirm-button` attribute.
  - Tick P1-13 in `docs/project-plan.md`.

## Out of scope

- **Turbo Stream toasts** pushed from the server (P3 notifications) and live
  regions for streams.
- **Modals loaded through Turbo Frames** and stacked modals.
- **New gems or npm pins.**
- **Changes to the drawer.** It already shipped in 3a and 3b.
- **Ticking build-plan item 4.** `/complete` ticks it, because this is its last
  sub-item.

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`.
Build all the steps in order. Run focused specs after each step and `bin/ci`
once at the end, then present one review packet. `/complete` makes the only
commit.

## Build steps

- [x] 1. **Toasts.**
  - Add `_toast` and `toast_controller.js`, switch `_flash` to the component,
    and add the toast CSS.
  - Done when:
    - The flash view spec covers roles, escaping, the Dismiss button and the
      empty state.
    - A system spec on `/admin/styleguide?demo=toasts` shows:
      - the notice leaves on its own, with a short delay value set in the test
      - the alert stays
      - Dismiss removes the alert
      - the notice stays while hovered
  - All of these pass.
- [x] 2. **Modal.**
  - Add `_modal` and `modal_controller.js`, plus a styleguide section with a
    modal.
  - Done when a system spec shows:
    - the trigger opens the dialog with focus inside it
    - Escape closes it with focus back on the trigger
    - the Close button and a backdrop click close it, with focus back on the
      trigger
    - content behind the dialog can't be reached with Tab while it's open
  - All of these pass.
- [x] 3. **Confirmation dialog.**
  - Add `_confirm` and `confirm_controller.js`, render the dialog in the three
    layouts, and add a styleguide confirm demo.
  - Done when a system spec shows:
    - submitting the `data-turbo-confirm` form opens the dialog with the
      message, the "Archive" label and focus on Cancel
    - Cancel and Escape keep the page with no submission and return focus to
      the trigger
    - Confirm submits and shows "Action confirmed."
    - a message containing `<b>` is shown as text
    - no native `confirm()` is ever called, checked by stubbing
      `window.confirm` to record calls
  - All of these pass.
- [x] 4. **Styleguide sections, request specs and docs.**
  - Done when:
    - Request specs cover:
      - the section headings, including the three new ones
      - `demo=toasts` renders both toasts
      - `demo=confirmed` renders the notice
      - an unknown `demo` renders no flash
    - The docs are updated and P1-13 is ticked.
    - The browser console has no errors.
    - `bin/ci` passes.

## Files / areas

- **New components:** `app/views/components/_toast.html.erb`, `_modal.html.erb`
  and `_confirm.html.erb`.
- **New controllers:** `app/javascript/controllers/toast_controller.js`,
  `modal_controller.js` and `confirm_controller.js`. They're picked up by
  `eagerLoadControllersFrom`, so no importmap change is needed.
- **Layouts:** `app/views/layouts/shared/_flash.html.erb`, plus
  `layouts/public.html.erb`, `layouts/auth.html.erb` and
  `layouts/shared/_app_shell.html.erb` to render `_confirm`.
- **Styles:** `app/assets/tailwind/application.css` (toast fade-out, with the
  reduced-motion rule).
- **Styleguide:** `app/controllers/admin/styleguides_controller.rb` (the `demo`
  allowlist in `show`) and `app/views/admin/styleguides/show.html.erb`.
- **Docs:** `docs/design-system.md` and `docs/project-plan.md`.
- **Specs:**
  - `spec/views/layouts/shared/_flash.html.erb_spec.rb`
  - `spec/requests/admin/styleguides_spec.rb`
  - `spec/system/feedback_spec.rb` (toasts, modal, confirm)

## Data / contracts

- **No persisted data, routes, gems or pins.** `GET /admin/styleguide` gains an
  optional `demo` query value, either `toasts` or `confirmed`.
- **Confirm hook:**

  ```js
  Turbo.config.forms.confirm = (message, formElement, submitter) => Promise<boolean>
  ```

- **HTML attributes later features use:**
  - `data-turbo-confirm="<message>"` on a form, button or link (Turbo's own).
  - Optional `data-confirm-button="<label>"` on the same element.
- **Toast controller value:** `data-toast-delay-value` (ms, default 5000). Set
  on notices only.

## Testing

- **View spec:** the flash partial.
- **Request specs:** the styleguide's `demo` values.
- **System specs** (`bundle exec rspec spec/system`): toast timing and
  dismissal, modal focus and closing, confirm accept, cancel and Escape, and
  escaping.
- Existing specs must keep passing.
- **Final gate:** `bin/ci`. It passed on `main` at `04c2b9f` (141 examples) in
  this session, and this spec starts from that same tree.

## Notes for the AI

- **Toast controller:** clear timers on `disconnect` too. Turbo caches pages,
  so a toast removed after the snapshot doesn't come back on restore. If it
  does, remove toasts in `turbo:before-cache` in the same controller.
- **Modal and confirm controllers:** bind the `close` and `cancel` listeners in
  `connect` and remove them in `disconnect`. Use the dialog's `close` event as
  the single point that restores focus and, for confirm, resolves the promise.
  Resolve each confirm promise exactly once.
- **Backdrop clicks:** a click whose `event.target` is the `<dialog>` itself
  landed outside `modal-box`.
- **Previous confirm method:** the confirm controller must keep the previous
  `Turbo.config.forms.confirm` and restore it on disconnect, because Turbo
  reconnects the controller on every visit.
- **Styles:** no inline styles. Toast fade-out uses CSS components gated by
  `prefers-reduced-motion`.
- **Escaping:** all messages and titles stay escaped in ERB. The confirm
  message is set with `textContent`.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":11567,"specSha256":"6dfe6fc35764f7a90d0828e07ec82944c7a92b414bbb71f6e33581d5be4472a3","branch":"refs/heads/feature/toasts-modal-and-confirm-dialog","head":"04c2b9f23b22d54d0ce78391e2afafbd23bd1253","baseRef":"refs/heads/main","baseCommit":"04c2b9f23b22d54d0ce78391e2afafbd23bd1253","sourceTree":"e407ee78767e8f10bfdd178f06b6ccff5db7f697","landing":"local-merge","absentOptional":[]} -->

## Try it now

1. Open http://localhost:3000/admin/styleguide?demo=toasts. A green notice and a red alert appear at the top right. The notice disappears after about 5 seconds, but not while your pointer is over it. The alert stays until you click its ×.
2. In the Modal section, click **Open modal**. Press Tab a few times: focus stays inside the dialog. Press Escape, and focus returns to **Open modal**.
3. In the Confirm dialog section, click **Archive project**. The dialog asks "Are you sure?" with focus on **Cancel**. Cancel leaves the page as it was. Click **Archive project** again and choose **Archive**, and the page reloads with "Action confirmed."
