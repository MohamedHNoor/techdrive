# Feature: Form builder and fields

**From build-plan:** feature 4b
**Build attempt:** 1
**Branch:** feature/form-builder-and-fields
**Status:** verified

## Goal

Deliver P1-12: `NodevaFormBuilder` and the field component. Every form that
later features build then gets the following without extra markup:

- visible labels
- hints
- inline errors linked with `aria-describedby`
- an error summary that takes focus after a failed submit

## Design reference

- **`docs/design-system.md`:**
  - §7 rows: form field, select, textarea, checkbox and toggle. These are built
    on daisyUI `fieldset`, `input`, `label`, `select`, `textarea`, `checkbox`
    and `toggle`.
  - §9: the accessibility checklist. Every control has a visible label. Errors
    are listed in an alert at the top and linked to their fields with
    `aria-describedby`. Focus moves to the error summary after a failed submit.
- **`docs/architecture.md` §10:** form errors are linked with
  `aria-describedby`.
- **Feature 4a's work:**
  - components with strict locals in `app/views/components/`
  - the `/admin/styleguide` page
  - the `alert` component's roles and icons

## In scope

- **`NodevaFormBuilder`** in `app/form_builders/nodeva_form_builder.rb`, a
  subclass of `ActionView::Helpers::FormBuilder`.
  - Set it as the app default with `default_form_builder NodevaFormBuilder` in
    `ApplicationController`, so `form_with` uses it everywhere.
  - Each of these field helpers renders `components/_field` around the stock
    Rails input:
    - `text_field`, `email_field`, `password_field`, `telephone_field`,
      `url_field`, `number_field`, `date_field` and `text_area`
    - `select`, which takes the same choices as Rails' `select`
    - `check_box`, with an optional `toggle: true` for the toggle style
  - Builder-only options, removed before the remaining options go to Rails:
    - `label:` overrides the label text. The default is the model's
      `human_attribute_name`, or the humanised attribute when the form has no
      object.
    - `hint:` adds hint text below the control.
    - `toggle:`, on `check_box` only.
  - Any other options pass through to the Rails helper unchanged, for example
    `autocomplete`, `required` and `data`. A given `class` is added to the
    daisyUI class, not swapped for it.
  - **Errors and ARIA.** When `object.errors[attribute]` is present:
    - The control gets `aria-invalid="true"` and the daisyUI error class
      (`input-error`, `select-error`, `textarea-error`, `checkbox-error` or
      `toggle-error`).
    - The field's messages are rendered below the control in
      `<p id="<field_id>_error">`.
  - `aria-describedby` lists the hint id (`<field_id>_hint`) and the error id,
    in that order, and only the ones that exist. With neither, the attribute is
    left out.
  - Ids come from `field_id(attribute)`, Rails' own id for the input. The label
    therefore targets the control, and summary links reach it.
  - Errors are cleared when the server re-renders the form without them. The
    builder holds no state between requests.
  - Forms without an object (`form_with url:`) render labels and hints with no
    errors.
- **`NodevaFormBuilder#error_summary`** renders `components/_error_summary`, and
  nothing when the object has no errors.
  - The summary is `role="alert"` with the error styling from `_alert`.
  - The heading reads "There is a problem with this form".
  - It lists every full message. A message for an attribute links to
    `#<field_id>`. A `:base` message is plain text.
  - The summary has `tabindex="-1"` and `autofocus`. Turbo focuses the first
    `[autofocus]` element when it renders, including the `422` response to a
    failed submit, so focus moves to the summary with no extra JavaScript.
  - Each form puts `f.error_summary` first. The builder doesn't insert it on its
    own.
- **`components/_field`**
  - Locals: `label:`, `field_id:`, `control:` (the rendered input HTML),
    `hint: nil`, `errors: []`, `inline: false`.
  - Stacked layout: label, then control, then hint, then errors.
  - Inline layout, for checkbox and toggle: the control and label side by side,
    then hint and errors.
  - Text locals are escaped. Only `control` is trusted, because the builder
    produces it.
- **Rails error wrapping:** set
  `config.action_view.field_error_proc = ->(html_tag, _instance) { html_tag }` in
  `config/application.rb`. Without it, Rails wraps invalid fields in
  `div.field_with_errors`, which breaks the layout and duplicates the builder's
  job.
- **Styleguide** (local only). Add a "Forms" section to `/admin/styleguide`
  using an in-memory sample object, an `ActiveModel::Model` with validations.
  No table or migration.
  - Covers text, email, password, select, textarea, checkbox and toggle fields,
    each with a hint where it helps.
  - Submitting sends `PATCH /admin/styleguide`. The route becomes
    `resource :styleguide, only: %i[ show update ]`, still drawn only in
    development and test.
  - Invalid input re-renders the page with status `422`, the error summary and
    the inline errors. Valid input redirects to the page with
    `notice: "Sample form is valid."`.
  - The sample's validations:
    - name required
    - email required, in a valid format
    - plan included in the select options
    - terms accepted
  - The sample accepts only its own attributes, through `params.expect`.
- **Docs:**
  - `docs/design-system.md` §7: note that the default builder, `error_summary`
    and Turbo `autofocus` meet §9.
  - Tick P1-12 in `docs/project-plan.md`.

## Out of scope

- **4c:** toast, modal and confirm. The flash partial stays as it is, so the
  valid-submit notice shows in the current flash region.
- **New dependencies:** file upload fields (P4), radio groups, date pickers,
  rich text, and anything that needs a new dependency.
- **axe-core automated checks.** `testing-strategy.md` plans them, but that's a
  separate dependency decision.
- **Required-field markers.** Neither the plans nor the design system define
  them.
- **Real forms.** Sign-in and later forms arrive in feature 5 onwards.

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`.
Build all the steps in order. Run focused specs after each step and `bin/ci`
once at the end, then present one review packet. `/complete` makes the only
commit.

## Build steps

- [x] 1. **Field component, text-style fields and error wiring.**
  - Add `components/_field` and `NodevaFormBuilder`, covering the text-style
    helpers and `text_area`. Register the builder as the default and set
    `field_error_proc`.
  - Done when builder specs, rendering through a view context with an
    `ActiveModel` test object, show all of these passing:
    - each label's `for` matches its control's id
    - default and overridden label text
    - the hint has its id
    - `aria-describedby` for the hint only, the error only, and both in order
    - no `aria-describedby` without a hint or an error
    - `aria-invalid` and the error class only when there are errors
    - the error message's id and text
    - passed-through attributes and a merged `class`
    - escaped label, hint and error text
    - no `field_with_errors` wrapper
    - a form without an object renders with no errors
- [x] 2. **Select, checkbox and toggle.**
  - Done when specs show all of these passing:
    - `select` renders the given choices with a label and error wiring, using
      the `select` and `select-error` classes
    - `check_box` renders the inline layout with its hidden field kept
    - `toggle: true` uses `toggle` instead of `checkbox`
    - the `toggle:` option is never written out as an HTML attribute
- [x] 3. **Error summary.**
  - Done when specs show all of these passing:
    - nothing is rendered without errors
    - with errors there is a `role="alert"` summary with `tabindex="-1"` and
      `autofocus`, the heading, and one item per full message
    - attribute messages link to `#<field_id>`, and those ids exist on the
      controls
    - a `:base` message has no link
    - messages are escaped
- [x] 4. **Styleguide forms section and docs.**
  - Add the sample object, the `update` action and route, the Forms section,
    and the doc updates.
  - Done when:
    - Request specs show:
      - `PATCH` with invalid params returns 422 with the summary and inline
        errors
      - `PATCH` with valid params redirects with the notice
      - attributes outside the permitted list are ignored
    - A system spec shows that submitting the empty sample form re-renders with
      focus on the error summary. Following a summary link moves focus to that
      field.
    - The browser console has no errors.
    - `bin/ci` passes.
  - If Turbo doesn't focus the `autofocus` summary after the 422 render, stop
    and revise the spec. Don't add a workaround.

## Files / areas

- **New:** `app/form_builders/nodeva_form_builder.rb`,
  `app/views/components/_field.html.erb` and
  `app/views/components/_error_summary.html.erb`. `app/form_builders/` is
  autoloaded like any `app/` subfolder.
- **Configuration:** `app/controllers/application_controller.rb` (default
  builder) and `config/application.rb` (`field_error_proc`).
- **Styleguide:** `app/controllers/admin/styleguides_controller.rb` (sample
  object and `update`), `app/views/admin/styleguides/show.html.erb` (Forms
  section) and `config/routes.rb`.
- **Docs:** `docs/design-system.md` and `docs/project-plan.md`.
- **Specs:**
  - `spec/form_builders/nodeva_form_builder_spec.rb`
  - `spec/views/components/field_spec.rb`, if a case is clearer at the partial
    level
  - `spec/requests/admin/styleguides_spec.rb`
  - `spec/system/forms_spec.rb`

## Data / contracts

- **No persisted data, migrations, gems or pins.**
- **Builder API:**

  ```ruby
  f.error_summary
  f.text_field :name, label: "Full name", hint: "As it appears on invoices", autocomplete: "name"
  f.select :plan, [["Starter", "starter"], ["Growth", "growth"]], { include_blank: "Choose a plan" }, {}
  f.check_box :terms, label: "I accept the terms"
  f.check_box :updates, toggle: true, hint: "Monthly at most"
  ```

  - `select` keeps Rails' `(method, choices, options, html_options)` signature.
    `label:` and `hint:` go in `options`, and the classes go on the
    `html_options`.
- **Element ids** (from `field_id`):
  - control: `<field_id>`
  - hint: `<field_id>_hint`
  - error: `<field_id>_error`
- **Styleguide routes:** `GET` and `PATCH` on `/admin/styleguide`, drawn only
  in development and test. The sample params key is `sample`.

## Testing

- **Builder specs (logic):** ids, ARIA attributes, classes, escaping and option
  filtering.
- **Request specs:** the styleguide's `update`, for 422, redirect and strong
  params.
- **One system spec** (`bundle exec rspec spec/system`): focus moves to the
  summary after a failed submit, and a summary link focuses its field.
- Existing specs must keep passing.
- **Final gate:** `bin/ci`. It passed on `main` at `a8a43b7` (122 examples) in
  this session, and this spec starts from that same tree.

## Notes for the AI

- **Building controls:**
  - Call `super` for the control, so Rails keeps its value, name, id, hidden
    checkbox field and select options.
  - Build `aria` attributes by merging into any `aria:` or `"aria-describedby"`
    the caller passed, so a caller's own value isn't lost.
- **Errors:** read them only when `object.respond_to?(:errors)`. Messages use
  `object.errors.full_messages_for(attribute)`, joined into one `<p>` per field,
  each message on its own line.
- **Rendering the field partial:** use `@template.render("components/field", ...)`
  from the builder. Mark only the builder-produced control as safe.
- **Styles:** follow the no-inline-styles standard. Full-width inputs use the
  `w-full` utility.
- **Sample object:** keep it a small `ActiveModel::Model` class nested in
  `Admin::StyleguidesController`, for example
  `Admin::StyleguidesController::SampleForm`. Feature 6's admin-only move takes
  it along.
- **Valid redirect:** the redirect after a valid submit uses `see_other` for
  consistency with Turbo.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":12187,"specSha256":"aa10a03f5377c12654133af28600ed3582af9b4579515de2759f23737fce5569","branch":"refs/heads/feature/form-builder-and-fields","head":"a8a43b731fc08f00cbf1421b8f9c5d1137a7f0e4","baseRef":"refs/heads/main","baseCommit":"a8a43b731fc08f00cbf1421b8f9c5d1137a7f0e4","sourceTree":"dcc257056a6c1c04f7847b60b84336666854b25e","landing":"local-merge","absentOptional":[]} -->

## Try it now

1. Open http://localhost:3000/admin/styleguide#forms and click **Submit sample** without filling anything in. A red summary appears at the top of the form and takes focus, and four fields show their errors.
2. Click **Email can't be blank** in the summary. The cursor moves into the Email field and the errors stay.
3. Fill in a name, a valid email and a plan, tick **I accept the terms**, and submit. The page reloads with "Sample form is valid."
