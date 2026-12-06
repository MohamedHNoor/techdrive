# Feature: Sitemap

**From build-plan:** feature 15
**Build attempt:** 1
**Status:** verified
**Branch:** feature/sitemap

## Goal

Search engines can find every public page from one `sitemap.xml`, and
`robots.txt` points them to it. The public site is currently the home page plus
the privacy and terms pages. Feature 16 adds `/contact`.

## In scope

- `GET /sitemap.xml`: an XML sitemap in the sitemaps.org 0.9 format, with
  absolute `<loc>` URLs. `/` is always listed. `/privacy` and `/terms` are
  listed only while their `Page` is published.
- `GET /robots.txt`: served by the app instead of the static
  `public/robots.txt`. It still allows every crawler, as today, and adds a
  `Sitemap:` line with the absolute sitemap URL.
- Request specs for both.

## Out of scope

- `/contact` in the sitemap. Feature 16 adds it along with the page.
- `<lastmod>`, `<changefreq>` and `<priority>`. They are optional in the
  protocol, and no stored timestamp tracks changes to the fixed home page, so a
  `lastmod` would be wrong.
- Meta tags, canonical URLs, Open Graph and JSON-LD. These already exist in
  `app/views/public/shared/_seo_tags.html.erb` and `app/helpers/seo_helper.rb`.
- `Disallow` rules for `/admin` or `/portal`. Nobody asked for them, both areas
  already require sign-in, and listing them would advertise the paths.
- Image variants, draft preview, sitemap index files and pinging search
  engines.

## Build loop

`workflow.stepReview` is `feature` and `checkpointCommits` is `disabled`: build
both steps, then hand over one review packet. `/complete` makes the only commit.

## Build steps

- [x] 1. **Sitemap.** Inside the existing `scope module: :public, format: false`
   block in `config/routes.rb`, add a GET route for exactly `/sitemap.xml` (named
   `sitemap`) to `Public::SitemapsController#show`, with a default `xml` format.
   The controller inherits `Public::BaseController` and builds the URL list in one
   place:
   - `root_url`
   - `public_page_url(slug)` for each published `Page` whose slug is in
     `Page::SYSTEM_PAGES` other than `home`, in `in_site_order`

   Render `app/views/public/sitemaps/show.xml.builder` with no layout. Add
   `spec/requests/public/sitemap_spec.rb`.
   Done when: `bundle exec rspec spec/requests/public/sitemap_spec.rb` passes and
   proves each of the following:
   - A signed-out request gets 200 with `application/xml` and a body starting
     with `<?xml`, under the `http://www.sitemaps.org/schemas/sitemap/0.9`
     namespace.
   - `http://www.example.com/` is listed even when no home `Page` row exists.
   - A published privacy page is listed and a draft terms page is not.
   - Published rows for removed pages (`about`, `process`, `pricing`, `contact`)
     are not listed.
   - Every `<loc>` is absolute and uses the request host.
   - `GET /sitemap` answers 404.

- [x] 2. **robots.txt.** Delete `public/robots.txt`. Static files are served
   before routes, so leaving it would shadow the new route. Inside the same public
   scope, add a GET route for exactly `/robots.txt` (named `robots`) to
   `Public::RobotsController#show`, with a default `text` format. It renders
   `app/views/public/robots/show.text.erb`: the existing robotstxt.org comment,
   `User-agent: *`, an empty `Disallow:`, a blank line, then
   `Sitemap: <%= sitemap_url %>`. Add `spec/requests/public/robots_spec.rb`.
   Done when:
   - `bundle exec rspec spec/requests/public` passes, proving a signed-out
     request gets 200 with `text/plain`, the body contains `User-agent: *`, an
     empty `Disallow:` and `Sitemap: http://www.example.com/sitemap.xml`, and no
     other `Disallow` rule.
   - `public/robots.txt` no longer exists.
   - `bin/ci` passes every step except the existing `bin/bundler-audit` failure
     on image_processing 1.14.0 (see Notes).

## Files / areas

- `config/routes.rb`: two routes in the public scope.
- `app/controllers/public/sitemaps_controller.rb` (new)
- `app/controllers/public/robots_controller.rb` (new)
- `app/views/public/sitemaps/show.xml.builder` (new; Builder ships with Action View)
- `app/views/public/robots/show.text.erb` (new)
- `public/robots.txt` (deleted)
- `spec/requests/public/sitemap_spec.rb` (new)
- `spec/requests/public/robots_spec.rb` (new)

## Data / contracts

- No schema change, no new stored data, no new gem, no new env var.
- `/sitemap.xml` answers GET (and HEAD) with `Content-Type: application/xml;
  charset=utf-8` and this shape:

  ```xml
  <?xml version="1.0" encoding="UTF-8"?>
  <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
    <url><loc>https://HOST/</loc></url>
    <url><loc>https://HOST/privacy</loc></url>
  </urlset>
  ```

- The sitemap lists exactly what the site serves:
  - The home page always renders, because `Public::PagesController#home` uses
    `find_by`, not `find_by!`.
  - Privacy and terms answer 404 while they are drafts.
  - Rows left from removed pages are never served.
- Host: URLs use the request's protocol and host, just like the canonical tags
  in `_seo_tags`. Production accepts only `APP_HOST` (`config.hosts`) and forces
  SSL, so production URLs are `https://APP_HOST/...`.
- `/robots.txt` answers with `Content-Type: text/plain; charset=utf-8` and
  allows everything, as the current static file does.
- Both routes are public, need no sign-in, and make no Pundit call, matching
  `Public::PagesController`. Neither reads a parameter or renders user text:
  every URL comes from route helpers and fixed slugs.
- The sitemap is built on each request: at most 3 URLs from one query, with no
  caching.

## Testing

- Request specs as listed in the steps. Run `bundle exec rspec spec/requests/public`,
  then the full `bin/ci`.
- No system spec. Neither route has a UI.
- Baseline on `main` before this feature: RuboCop clean, importmap audit clean,
  Brakeman clean, RSpec 671 examples with 0 failures. `bin/bundler-audit` fails
  on image_processing 1.14.0 (two Critical advisories).

## Notes for the AI

- Each controller has only `show`. Do not add Pundit calls or a policy, since
  the public area does not use them.
- Under `format: false` the path is literally `/sitemap.xml`. Set the format
  with route `defaults` so that `/sitemap` and `/sitemap.xml.xml` do not route.
  Prove this with the spec rather than assuming it.
- `Public::BaseController` sets `layout "public"`, which exists only as HTML.
  Confirm the XML and text bodies come back unwrapped: the sitemap starts with
  `<?xml` and robots.txt holds no HTML.
- Keep the URL list in `Public::SitemapsController`, so feature 16 adds
  `/contact` with one line.
- Leave the `/contact` 404 expectation in `spec/requests/public/pages_spec.rb`
  alone. Feature 16 owns it.
- The image_processing advisories predate this branch and were recorded as
  remaining risk in the V2 redesign archive. Do not upgrade gems here; that
  belongs in its own `/fix`.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":6901,"specSha256":"7ad25d8233fec937a5151798df4bb894d9379d60e8f19b37260b23f90c329363","branch":"refs/heads/feature/sitemap","head":"b0b81b2058a39d0c97190ecd0901fc45c95afbeb","baseRef":"refs/heads/main","baseCommit":"b0b81b2058a39d0c97190ecd0901fc45c95afbeb","sourceTree":"71eae8d33aaf761461ceee05e3f6ece38ea002fb","landing":"local-merge","absentOptional":[]} -->

## Findings

No finding was resolved by this feature. Still open in the ledger at completion:

- F-18 [P2] open: the emailed sign-in code is written to the log by the mail delivery debug dump
- F-19 [P3] open: the challenge says a code was emailed when none was sent for this session
- F-20 [P3] open: a failed profile save empties the sidebar person link
- F-21 [P3] open: no regression spec for the MFA gate on /account or a side-effect-free cable connect
- F-22 [P3] open: the `PublicImage` writer still lets a whitespace-only string reach `find_signed!` (latent; no upload screen remains)
- F-23 [P3] open: the first settings save stores empty strings and audits untouched fields as changed
- F-25 [P3] open: every page section stores an empty Action Text row
- F-26 [P3] open: the authorization doc's audit catalogue omits services
- F-31 [P3] open: the JSON-LD helper comment misstates how stored text is escaped
- F-32 [P3] open: the "Manage content" staff permission still promises website editing
- F-33 [P3] open: the design docs still describe the removed homepage demo

## Remaining risk

- `bin/ci` fails only at `bin/bundler-audit`: image_processing 1.14.0 has two Critical advisories (GHSA-jm85-wxjw-3vv5, GHSA-v99p-m5vm-fqqc). This predates the feature and needs its own dependency `/fix`. Every other `bin/ci` step passed (RuboCop, importmap audit, Brakeman, RSpec 677 examples, 0 failures).
- Production URLs were not observed live. The specs show the sitemap and robots.txt take the request host, and production accepts only `APP_HOST` with forced SSL.

## Try it now

Run or do:

Start the app with `bin/dev`, then in another terminal:

```
curl -s http://localhost:3000/robots.txt && curl -s http://localhost:3000/sitemap.xml
```

Expected:

```
# See https://www.robotstxt.org/robotstxt.html for documentation on how to use the robots.txt file
User-agent: *
Disallow:

Sitemap: http://localhost:3000/sitemap.xml
```

followed by an XML `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">` whose first `<loc>` is `http://localhost:3000/`. `http://localhost:3000/privacy` and `/terms` appear only if those pages are published in your development data (the content script leaves them as drafts).

This proves:

robots.txt now comes from the app and points crawlers at the sitemap, and the sitemap lists the public pages the site actually serves.
