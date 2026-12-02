# Fix: Hero image hint and footer docs

**Type:** Fix
**Status:** verified
**Branch:** fix/hero-image-hint-and-footer-docs
**Fixes:** F-27, F-28

## The problem

Two stale statements left over from the public redesign (archived in
`blueprint/history/fixes/homepage-content-and-rendering.md`):

- **F-27.** The homepage hero always renders the interactive demo, so its image
  never appears. The admin section form still tells content managers the hero
  image is "Shown on desktop screens only"
  (`app/views/admin/page_sections/_form.html.erb:32`), and
  `PageSection::KIND_DESCRIPTIONS["hero"]` still promises "an image shown on
  desktop" (`app/models/page_section.rb:25`). The development content script
  also uploads the "Nodeva coding laptop" artwork and attaches it to the
  homepage hero (`db/content/populate.rb:18`, `:96`), where it is never shown.
  Picking an image for the homepage hero visibly does nothing.
- **F-28.** `docs/design-system.md:198` still says the public footer holds
  "footer links, contact details, social links from `site_settings`, legal
  links". Footer links were removed and the footer is now a slim bar.

## The fix

Make the admin contract and docs describe what the site actually does. No
rendering, schema or route changes.

- Hero form hint and kind description: say the image shows only on a hero
  outside the homepage (on desktop), because the homepage hero shows the
  interactive demo instead.
- Content script: stop creating the homepage hero artwork and stop attaching it
  to the homepage hero. Remove the now-unused `db/content/images/nodeva-hero.jpg`
  and its README row. Existing development content is left as it is; the script
  still never edits or deletes records it did not create.
- Design doc footer line: describe the slim bar (copyright, published legal
  pages, sign in or out) plus contact (phone, address) and social columns when
  the settings provide them.

Must not break: the hero section's other fields, image selection for heroes on
supporting pages, the content script's development-only guard and
edit-preservation behaviour, or the public footer.

## Build steps

- [x] **1. Correct the hero image contract and the footer doc.** Update the
  hero hint and kind description, drop the homepage hero artwork from the
  content script and its README and image folder, and rewrite the design-doc
  footer line.
  **Done when:** the admin section form for a hero says the image is not shown
  on the homepage; the hero kind description matches; running the content
  script on an empty CMS creates no hero media asset and leaves the homepage hero
  without an image while every service still gets its image; the design doc's
  footer line matches the rendered footer; no reference to `nodeva-hero.jpg`
  remains.
  **Evidence 2026-12-02:** `spec/requests/admin/page_sections_spec.rb` checks the
  new hero hint and kind description; `spec/tasks/content_population_spec.rb`
  checks an empty CMS gets 7 media assets, every service image, and no homepage
  hero image. `git grep` finds no `nodeva-hero` reference. Final `bin/ci`
  passed: RuboCop, gem and importmap audits, Brakeman and RSpec with
  848 examples, 0 failures.

## Verify

1. `bundle exec rspec spec/tasks/content_population_spec.rb spec/requests/admin/page_sections_spec.rb spec/models/page_section_spec.rb`,
   adding focused coverage for the hero hint and for the script attaching no hero image.
2. `bin/ci` (RuboCop, audits, Brakeman, full RSpec).
3. Open an existing hero section in Admin → Pages and read the image hint.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":3562,"specSha256":"5e08f3e30ff67740e1d4d42d4ad2855020d8da7863877d52a55758c8dcc03d1b","branch":"refs/heads/fix/hero-image-hint-and-footer-docs","head":"166f87ae8def572c6e65018ad37f1b1ee815fe58","baseRef":"refs/heads/main","baseCommit":"166f87ae8def572c6e65018ad37f1b1ee815fe58","sourceTree":"f7cf3a9e62beec3abec0872e631f0f0121876ad0","landing":"local-merge","absentOptional":[]} -->

## Try it now

1. Sign in as an administrator and open Admin → Pages → Home.
2. Edit the hero section and read the Image field's hint. It says the image is
   not shown on the homepage, where the hero shows the interactive demo.
3. On any page, choose "Add section" → Hero and read the description at the top.
   It says the homepage hero shows the interactive demo and an image shows on
   desktop on other pages.
