# Coding Standards

> Tuned by `/onboard` for a Rails 8.1 + Hotwire + Tailwind (daisyUI) + PostgreSQL
> app. The project is new, so items marked TODO are conventions to settle when
> the first feature needs them, not patterns that exist yet.

## Stack

- Ruby 3.4.4, Rails 8.1, Bundler (`Gemfile.lock`)
- Server-rendered ERB views; Hotwire (Turbo + Stimulus) for interactivity
- JavaScript through importmap-rails; no Node build step or `package.json`
- Assets via Propshaft; Tailwind CSS via tailwindcss-rails with daisyUI plugins
  (`app/assets/tailwind/`)
- PostgreSQL via Active Record; Solid Cache, Solid Queue, and Solid Cable for
  cache, jobs, and Action Cable
- Deployment: Docker + Kamal (`config/deploy.yml`)

## Rails conventions

- Follow Rails conventions over custom structure: RESTful resources in
  `config/routes.rb`, thin controllers, logic in models or small plain Ruby
  objects only once a model grows too large
- Prefer the seven standard controller actions; add a new resource controller
  rather than a custom action when it reads naturally
- Use strong parameters (`params.expect` / `params.require(...).permit(...)`)
  for every mass assignment
- Use Active Record validations and database constraints together for data
  integrity (`null: false`, foreign keys, unique indexes)
- Background work goes in Active Job classes under `app/jobs/` (Solid Queue)
- Do not add gems when Rails or the standard library already covers the need

## Hotwire

- Default to plain links and forms with Turbo Drive
- Use Turbo Frames and Turbo Streams for partial updates before reaching for
  custom JavaScript
- Stimulus controllers live in `app/javascript/controllers/`, one small job per
  controller, named `thing_controller.js`
- Pin new JavaScript with `bin/importmap pin`; never add a bundler

## File organization

- Controllers: `app/controllers/[resources]_controller.rb`
- Models: `app/models/[resource].rb`
- Views: `app/views/[resources]/`, with shared partials prefixed `_`
- Helpers: `app/helpers/` for view formatting only
- Stimulus: `app/javascript/controllers/[name]_controller.js`
- Plain Ruby objects: `app/models/` or a clearly named `app/` subfolder when
  needed. > TODO: settle once the first one is needed

## Naming

- Ruby: `snake_case` methods and variables, `CamelCase` classes, `SCREAMING_SNAKE_CASE` constants
- Files: `snake_case.rb`, matching the class name
- Controllers plural (`ProjectsController`), models singular (`Project`)
- Style is enforced by `bin/rubocop` (rubocop-rails-omakase); fix offenses
  rather than disabling cops

## Styling

- Tailwind utility classes in ERB, with daisyUI components (`btn`, `card`, etc.)
  where they fit
- Theme customization goes in `app/assets/tailwind/` (`application.css`,
  `daisyui-theme.mjs`)
- No inline `style` attributes
- > TODO: light/dark theme preference

## Database

- Schema changes only through migrations (`bin/rails generate migration`, then
  `bin/rails db:migrate`); commit `db/schema.rb` with the migration
- Never edit a migration that has already been merged; add a new one
- No N+1 queries. Every association a view, serializer, job or loop reads
  per record is loaded up front with `includes`, `preload` or `eager_load`
  in the controller, query or service, never lazily one record at a time.
  Counts and sums over a collection use a grouped query or a counter, not a
  query per row. A collection spec should fail when the preload is removed
  (for example by counting queries), and reviews treat an N+1 as a defect.

## Authentication and authorization

- > TODO: not set up. Rails 8 ships `bin/rails generate authentication`; decide
  when a feature first needs users
- Once users exist, scope every user-owned query through the current user
  (`Current.user.projects.find(params[:id])`); never trust a client-supplied
  user id

## Error handling

- Let Rails render standard error pages (custom ones live in `public/`)
- On failed validation, re-render the form with `status: :unprocessable_entity`
  and show model errors inline
- Use `flash` notices for user-facing success and failure messages
- Rescue only specific, expected exceptions; do not swallow errors

## Testing

The blueprint installs no test runner; testing is opt-in at the project level,
because the overlay can't know your stack. Adding unit testing is an explicit
setup task the AI can do through the normal workflow, either as a build-plan item
or with `/tests`. The setup should choose the stack-native runner, wire the
scripts or commands, add a small example test, and update the Commands section
of `AGENTS.md`.

When `AGENTS.md` declares a `Verify` command, treat it as the umbrella automated
gate. It combines only the checks this project actually has, in this order when
available: typecheck, tests, then build. The command does not enable an absent
test runner or replace focused evidence. It gives local work and optional CI one
exact command to run. `/ci` owns Verify and CI setup. `/tests` adds the real test
command to Verify when it already exists, but never creates CI only because
testing was configured.

**The opt-in switch is one signal: a `test` command in the Commands section of
`AGENTS.md`.** Declare one and **tests become a gate for logic-bearing steps**,
not an optional extra; leave it out and the loop verifies logic with the evidence
it already uses (run it, a screenshot, the build). Adding the runner is itself a
deliberate step, never a silent mid-step install. This is the single definition
of the switch; the skills and `ai-interaction.md` only point back here.

- **What to test (the scope rule):** pure logic where a wrong answer is possible -
  parsers, formatters, validators, id/slug builders, server actions. These have
  assertable inputs and outputs and real edge cases (empty, missing, malformed).
- **What not to test:** UI components and integration-level surfaces (render or
  export routes, anything driving a real browser or external service). Verify those
  with a screenshot and the build, not brittle unit tests.
- **The gate (when a runner is configured):** a build step that adds in-scope logic
  must ship a passing test in the same reviewable diff. The project's test command
  must be green before the step is approved, before any checkpoint commit, and
  before `/complete` merges. UI and integration-only steps are exempt and ride on
  screenshot plus build evidence.
- **When it's named:** the `/feature` spec's Testing section predicts the coverage,
  `/implement` writes the test with the step, and if a step surfaces logic the spec
  didn't foresee, add a focused test then.
- An empty suite should fail, not pass, so "no tests ran" never looks like "passed".
- Test files follow the stack convention (for this app, `spec/` mirroring `app/`).
- Run them via the project's test command (see Commands in `AGENTS.md`), not a
  hardcoded tool name.

Stack binding: this Rails app has the `rspec` gem in its Gemfile but no
`rspec-rails`, `spec/` directory, or test command yet, so there is no test gate.
When `/tests` sets it up, prefer RSpec via `rspec-rails`, with specs under
`spec/` mirroring `app/` (for example `spec/models/project_spec.rb`) rather
than next to source files. Model validations, scopes, and plain Ruby objects are
in scope; views are verified with the browser and the running app.

## Browser Verification

For UI and integration behavior, prefer real browser evidence over reading the
code and assuming it works.

- Browser automation is separately opt-in through `/tests browser`. That setup
  reuses a compatible runner or prefers Playwright for supported projects, then
  documents the exact command as `Browser tests` in `AGENTS.md`.
- When `Browser tests` is declared, add focused coverage for stable behavioral
  done-whens when it is proportionate, and run the documented command during
  `/check`. Do not assume it proves visual fidelity, real authenticated-profile
  behavior, browser chrome, or another claim the test does not observe.
- If no Browser tests command is declared, do not add a runner silently in the
  middle of an unrelated feature. Use the available dev server, browser
  screenshots, build output, API output, or manual evidence instead.
- Browser tests are not part of the default Verify command or CI unless the user
  separately chooses that slower gate.
- Browser evidence is especially important for flows that click, type, submit,
  navigate, download files, render complex layouts, or depend on client-side
  state.

## Code Quality

- No commented-out code unless specified
- No unused imports or variables
- Keep functions under 50 lines when possible

## Comments

Write code that explains itself; comment only what the code cannot say.
Over-commenting is a common AI tell, so resist it.

- Comment the **why**, not the **what**. Delete any comment that restates the code.
- No banner/header blocks, section dividers, or step-by-step narration of obvious
  code. A file does not need a comment announcing each region.
- A comment earns its place only when it captures something the code can't: a
  non-obvious decision, a gotcha or workaround, why a value is what it is, or a
  link to a spec or issue.
- Prefer self-documenting names and small functions over explanatory comments.
- Keep doc comments minimal: a one-line purpose on an exported type or function is
  plenty; don't write JSDoc that just repeats the signature.
- When in doubt, leave the comment out.

## Writing

- No em dashes (U+2014) in generated content: docs, comments, commit messages,
  READMEs, specs. They read as AI-generated.
- Use a hyphen for `term - description` separators; rephrase prose with commas,
  parentheses, or a colon. Avoid en dashes and the ellipsis character too.
