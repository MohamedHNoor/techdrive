# Feature: Proposal PDF

**From build-plan:** feature 21d
**Build attempt:** 1
**Status:** verified
**Branch:** feature/proposal-pdf

## Goal

Staff who manage leads can download a draft proposal as a PDF from its preview
page. The PDF is built in two parts:

- `ProposalSnapshot` captures the proposal's commercial details as a plain,
  JSON-safe hash.
- `ProposalPdf` renders only from that hash.

Feature 22 can then store the same hash at issue and regenerate the same
document from it (ADR-013). A draft PDF is rendered when it is requested. It is
never stored, and it is marked as a draft on every page so a copy sent out by
hand cannot pass for an issued proposal.

Owner decisions on 2026-12-14:

- OD-05 is confirmed: Prawn and prawn-table (ADR-016).
- `GenerateDocumentPdfJob` and the private `pdf` attachment move to feature 22.
  The build plan already says so.
- Draft PDFs are visibly marked as drafts.

## In scope

- Gems: `prawn` and `prawn-table`, plus `pdf-reader` in the test group only, so
  specs can read the text back.
- Brand fonts embedded as static TrueType files in `vendor/fonts/`, with their
  SIL Open Font License texts. Prawn's built-in fonts only cover Windows-1252,
  so a name with a macron (ā) would raise without them.
- `ProposalSnapshot.build(proposal)`: the snapshot hash under Data / contracts.
- `ProposalPdf.new(snapshot).render`: an A4 PDF covering every PRD §7 field the
  preview shows, in the preview's order.
- `GET /admin/proposals/:proposal_id/pdf`: authorized by `Admin::ProposalPolicy#show?`,
  answering with the draft PDF as an attachment.
- A "Download PDF" button on the proposal preview page.
- Doc updates: ADR-016 accepted, OD-05 resolved, PDF notes in
  `docs/integrations.md`, the download in `docs/authorization.md`, and the
  attachment marked as feature 22 in `docs/database-schema.md`.

## Out of scope

- `GenerateDocumentPdfJob`, `has_one_attached :pdf`, storing a PDF, and serving
  a stored PDF through a short-lived URL (22, ADR-017).
- Numbers, issuing, the `snapshot` and `snapshot_digest` columns, and the digest
  rule (22). Feature 22 may add keys to the snapshot.
- Emailing a PDF (22).
- PDF access for recipients or clients: the signed review link (22) and the
  portal (30).
- Invoice, receipt and credit note PDFs (36, 38).
- PDF links anywhere except the preview page: not on the proposals list, the
  lead page, or an organisation's Proposals tab.
- Tagged (PDF/UA) output. Prawn cannot produce it, and the HTML preview stays
  the accessible version of the same content.
- Fallback fonts for scripts the brand fonts lack (CJK, emoji).
- Updating the open-decision tables in `blueprint/project-plan.md` and the
  overview. Those are user-owned plan edits followed by `/overview`.

## Build loop

`workflow.stepReview` is `feature` and `workflow.checkpointCommits` is
`disabled`. Build every step. Each step's focused specs must pass before its
box is checked. Run the full gate once at the end, then present one review
packet. `/complete` makes the feature commit.

Configured gates (`qualityGates.regular`):

- Audit and Check are `manual`.
- Independent review is `when-sensitive`. It is selected, because this work adds
  a new authorized endpoint that serves private commercial documents, and three
  third-party gems.
- Try guide is `when-testable`. A safe direct path exists (open a draft and
  click Download PDF), so it is selected.

## Build steps

- [x] 1. **Proposal snapshot.** Add `app/models/proposal_snapshot.rb` with
  `ProposalSnapshot.build(proposal)`. It returns the hash defined under Data /
  contracts. It reads only the saved proposal, its items and milestones in
  position order, its lead or client organisation, and `SiteSetting.current`.
  - **Done when:** `spec/models/proposal_snapshot_spec.rb` passes. It covers:
    - A lead proposal: the client name is the lead's company name, or nil
      without one; the address lines are empty; the country is
      `Country.name_for` the lead's country.
    - An organisation proposal: the address lines skip blank parts and join
      city, region and postcode as `"Ponsonby, Auckland 1011"`.
    - Items in position order, with the quantity as a decimal string (`"1.5"`).
    - Percentage, fixed-amount and empty schedules: `milestone_split` is nil
      when there are no milestones.
    - A proposal with no tax: `tax_rate_bps` and `tax_label` are nil.
    - Agency details from a `SiteSetting` row, and the `"TechDrive"` default
      when there is no row.
    - `"number"` is nil.
    - `JSON.parse(JSON.generate(snapshot)) == snapshot`.

- [x] 2. **Prawn setup and the document frame.**
  - Add `prawn` and `prawn-table` to the Gemfile, `pdf-reader` to the test
    group, and run `bundle install`.
  - Download static TTF files into a new, empty scratch directory: Geist
    Regular and Bold, and Bricolage Grotesque Bold. Take them from the
    upstream OFL releases. Confirm each is a real TrueType file, then copy it
    and its licence (`OFL-Geist.txt`, `OFL-BricolageGrotesque.txt`) into
    `vendor/fonts/`.
  - Add `app/pdfs/proposal_pdf.rb`. Register the families with
    `font_families.update` and use Geist as the document font. Render:
    - The header: the agency's name and contact details, with
      "Draft proposal" on the right.
    - The title, then the "Prepared for" block.
    - The Project section (scope, deliverables, timeline).
    - Commercial terms (billing model, currency, expiry date, payment terms).
    - Terms and conditions.
    - A footer on every page with "Draft, not issued" and "Page X of Y".
    - The PDF's Title property set to the proposal title.
  - Add `spec/support/pdf_helpers.rb` with helpers that return the whole
    document's text and each page's text, using `pdf-reader`.
  - **Done when:** these `spec/pdfs/proposal_pdf_spec.rb` examples pass, using
    literal snapshot hashes with no database rows:
    - A full snapshot shows every value above in the extracted text.
    - Optional fields that are not given (scope, deliverables, timeline,
      expiry date, payment terms, terms and conditions) are left out, with no
      empty heading.
    - "Ngāti Whātua Ōrākei" and "Zoë" come back exactly.
    - Text containing an emoji renders without an error.
    - `<b>bold</b> <link href="x">` comes back as literal text.
    - A render of the snapshot and a render of its JSON round-trip give the
      same text.
    - The Title property equals the proposal title.
    - `bin/bundler-audit` passes.

- [x] 3. **Line items, totals and milestones.**
  - The line items table has Description, Quantity, Unit amount and Amount
    columns. The header row repeats on every page, quantity and amounts are
    right-aligned, quantities drop insignificant zeros up to two decimals, and
    amounts use `money` (`NZD 1,250.00`). With no lines, it shows
    "No line items yet." instead.
  - The totals block shows Subtotal, then the tax line (`GST (15%)`, or
    "No tax"), then Total.
  - The milestones section appears only when there are milestones. It shows
    Milestone (the title, with any description below it), Due date ("Not set"
    when empty), Percentage (percentage schedules only) and Amount.
  - **Done when:**
    - Spec examples pass for: every amount, quantity, tax line and milestone
      value in a full snapshot; no Percentage column on a fixed-amount
      schedule; and 80 lines spanning pages, with "Description" in page 2's
      text and "Page 2 of" in the footer.
    - A stress snapshot renders without error and its text contains
      `NZD 1,000,000,000,000.00`. It uses a 150-character title, a
      500-character line description with no spaces, a 2,000-character
      milestone description, and the maximum amount.
    - A PDF rendered from a development proposal with lines and milestones,
      written to `tmp/` through `bin/rails runner`, is opened and read page by
      page. Nothing overlaps, nothing is clipped, and the draft label and page
      numbers are on every page. Record what was seen.

- [x] 4. **Authorized download.**
  - In `config/routes.rb`, add `scope module: :proposals do resource :pdf, only: :show end`
    inside `resources :proposals`.
  - Add `app/controllers/admin/proposals/pdfs_controller.rb`. It authorizes
    `[ :admin, Proposal ], :show?` before any lookup, then finds the proposal
    through `policy_scope([ :admin, Proposal ])` with its lead, organisation,
    items and milestones preloaded. It answers with
    `send_data ProposalPdf.new(ProposalSnapshot.build(proposal)).render,
    type: :pdf, disposition: :attachment, filename:`, using the filename rule
    under Data / contracts.
  - On `app/views/admin/proposals/show.html.erb`, add a "Download PDF" outline
    button (icon `doc`, `data: { turbo: false }`) next to Edit. It shows for
    everyone who can view the page, including when the party is archived.
  - **Done when:**
    - `spec/requests/admin/proposals/pdfs_spec.rb` passes:
      - An admin and staff with `can_manage_leads` get 200 for a lead proposal
        and an organisation proposal, and for one whose party is archived. The
        response is `application/pdf` with an attachment Content-Disposition
        and the expected filename, and its body starts with `%PDF` and contains
        the title.
      - A title with no Latin characters gives `proposal-draft.pdf`.
      - Staff without the flag get 403, even for an unknown id.
      - An unknown id gives 404 for allowed users.
      - Signed-out visitors and client users get the same outcome
        `spec/requests/admin/proposals_spec.rb` already asserts for them.
    - The show examples in `spec/requests/admin/proposals_spec.rb` assert the
      button's href and `data-turbo="false"`.

- [x] 5. **Docs and final gate.**
  - `docs/decisions.md`: mark ADR-016 Accepted (2026-12-14, OD-05) and the OD-05
    row as resolved (Prawn and prawn-table).
  - `docs/integrations.md` §5: brand fonts are now static Geist and Bricolage
    Grotesque TTFs in `vendor/fonts/`, not Inter and Space Grotesk. Drafts are
    rendered on request, marked as drafts, and never stored. The job and
    attachment arrive in 22.
  - `docs/authorization.md`: add the PDF download to the proposals row.
  - `docs/database-schema.md`: mark `has_one_attached :pdf` as feature 22.
  - **Done when:** `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`
    and `bin/bundler-audit` all pass, with results recorded.

- [x] 6. **Repair independent-review findings F-52 (P2) and F-53 (P3).** The
  owner asked for both on 2026-12-14, after the review of checkpoint `a766229`.
  - **F-52:** in `ProposalPdf#draw_table`, draw each line of a milestone
    description as its own spanning muted row, split on CRLF, CR or LF. A blank
    line keeps its height, and only the last line has the bottom border, so
    prawn-table can break a long description between pages. Draw item
    descriptions and milestone titles `squish`ed onto one line.
  - **F-53:** ADR-016 says draft proposal PDFs are rendered on request, marked
    as drafts and never stored. Issued documents' PDFs are made by jobs and
    stored (proposals from 22).
  - **Done when:**
    - Two new `spec/pdfs/proposal_pdf_spec.rb` examples pass, and both fail
      against `a766229`:
      - A 100-line CRLF milestone description with blank lines shows every
        non-blank line in order across pages, and the last page still has the
        footer and Terms and conditions.
      - A crafted 60-line item description and a two-line milestone title
        each come back on one line.
    - A 100-line render read as page images shows every line, the header
      repeated, and the footer clear.
    - Both findings are `fixed` in the ledger, awaiting re-review.
    - `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager` and
      `bin/bundler-audit` pass.

## Files / areas

- `Gemfile`, `Gemfile.lock`: add `prawn`, `prawn-table`, and `pdf-reader` (test).
- `vendor/fonts/`: the TTF files and their OFL licence texts (new).
- `app/models/proposal_snapshot.rb` (new).
- `app/pdfs/proposal_pdf.rb` (new; `app/pdfs/` is autoloaded like any `app/`
  folder).
- `app/controllers/admin/proposals/pdfs_controller.rb` (new).
- `config/routes.rb`: the nested `resource :pdf`.
- `app/views/admin/proposals/show.html.erb`: the button.
- `spec/models/proposal_snapshot_spec.rb`, `spec/pdfs/proposal_pdf_spec.rb`,
  `spec/requests/admin/proposals/pdfs_spec.rb`, `spec/support/pdf_helpers.rb`
  (new). `spec/requests/admin/proposals_spec.rb` (button).
- `docs/decisions.md`, `docs/integrations.md`, `docs/authorization.md`,
  `docs/database-schema.md`.

## Data / contracts

**Snapshot.** This is an in-memory hash. Nothing is stored in 21d. Keys are
strings and values are only strings, integers, nil, arrays and hashes, so the
hash survives a JSON round trip unchanged. Feature 22 stores it and chooses the
digest's canonical form.

```ruby
{
  "number" => nil,                       # assigned at issue (22)
  "title" => "Website rebuild",
  "agency" => { "name" => "TechDrive", "email" => nil, "phone" => nil, "address" => nil },
  "recipient" => { "name" => "Aroha Ngata", "email" => "aroha@example.co.nz" },
  "client" => { "name" => "Kōwhai Ltd", "address_lines" => ["12 Ponsonby Road", "Ponsonby, Auckland 1011"], "country" => "New Zealand" },
  "scope" => nil, "deliverables" => nil, "timeline" => nil,
  "billing_model" => "fixed_price",      # fixed_price | milestone | hourly
  "currency" => "NZD",
  "items" => [{ "description" => "Design", "quantity" => "1.5", "unit_amount_cents" => 100000, "amount_cents" => 150000 }],
  "subtotal_cents" => 150000, "tax_rate_bps" => 1500, "tax_label" => "GST",
  "tax_cents" => 22500, "total_cents" => 172500,
  "milestone_split" => "percentage",     # percentage | amount | nil when there are no milestones
  "milestones" => [{ "title" => "Deposit", "description" => nil, "due_on" => "2027-01-31", "percentage_bps" => 3000, "amount_cents" => 51750 }],
  "payment_terms" => nil, "terms_and_conditions" => nil,
  "expires_on" => "2027-02-28"           # ISO 8601 date or nil
}
```

- `quantity` is `BigDecimal#to_s("F")`.
- Dates are ISO 8601 strings.
- `percentage_bps` is nil on a fixed-amount schedule.
- A lead's `"client"` is its company name (or nil), no address lines, and its
  country name. An organisation's is its name, address lines, and country name.

**ProposalPdf.**
- `ProposalPdf.new(snapshot).render` returns the PDF as a binary String. It
  reads only the string-keyed snapshot: no Active Record, `SiteSetting`,
  `Current` or clock.
- Pure helpers are allowed: `money`, `Proposal.format_basis_points`,
  `I18n.l(date, format: :long)` (the en-NZ default locale gives "31 January
  2027"), and the number formatting in ActiveSupport.
- `"number" => nil` means a draft: "Draft proposal" in the header and
  "Draft, not issued" in every footer.
- User text is drawn literally. Never pass `inline_format: true` to Prawn text
  or to prawn-table cells holding snapshot values.

**Download.**
- `GET /admin/proposals/:proposal_id/pdf` (`admin_proposal_pdf_path`).
- 200 `application/pdf`, `Content-Disposition: attachment`.
- The filename is `"#{title.parameterize.presence || "proposal"}-draft.pdf"`.
  Only `[a-z0-9-]` comes from user text.
- 403 for staff without `can_manage_leads`, checked before lookup. 404 for an
  id outside the policy scope.
- Signed-out and client handling come from `Admin::BaseController`, unchanged.
- No audit row or lead activity: downloading a draft changes nothing.
- Feature 22 keeps this URL and policy, and adds serving the stored PDF for
  issued proposals.

## Testing

Test command: `bundle exec rspec`.

New specs:
- The snapshot model spec covers the logic rules.
- The PDF spec reads the text back with `pdf-reader`. It covers content, the
  draft label, Unicode, literal markup, page spanning, stress limits and JSON
  round-trip equality.
- The request spec covers the authorization matrix, headers and filename.

There is no system spec. A download in headless Chrome is brittle, the request
spec covers the endpoint, and step 3 records a visual read of a real PDF. Tests
cannot judge layout, so that visual read is the layout evidence, and `/check`
can repeat it in the running app.

Baseline before this feature (2026-12-14, `main` at `26f8160`):
`bundle exec rspec` gave 1733 examples, 0 failures; `bin/rubocop` inspected
365 files with no offenses.

## Notes for the AI

- **Snapshot only.** If `ProposalPdf` needs a value, add it to the snapshot.
  Never reach back into the proposal. This is what lets feature 22 regenerate
  an identical PDF from the stored hash. Do not add a schema version key now.
- **Fonts.** Use static TTFs, because Prawn would embed only the default
  instance of a variable font. Treat the downloads as untrusted. If no static
  Bricolage Grotesque Bold exists upstream, use Geist Bold for headings and
  say so in the review. Do not substitute another family. Keep Prawn's default
  subset embedding. Set the document font before drawing anything, so nothing
  falls back to Helvetica.
- **Missing glyphs.** If Prawn raises on an emoji instead of drawing an empty
  box, stop and report it before adding fallback fonts.
- **Omitted fields.** Optional fields that are not given are left out of the
  PDF. The preview says "Not given", but the PDF is the client-facing document.
- **Layout.** Follow the preview's section order and wording ("Fixed price",
  "No tax", "Not set").
- **Request flow.** Rendering happens inside the request. Drafts have no line
  limit, which is acceptable for drafts. Stored, job-rendered PDFs arrive in
  22.
- **Authorization.** Authorize the class before the lookup, then load through
  `policy_scope`, following `Admin::Leads::ArchivesController`, so refused
  staff always get 403, never 404.
- **No service object.** This is a read of one aggregate, so it needs no
  `app/services/` object.
- **Turbo.** The button needs `data: { turbo: false }`. Otherwise Turbo fetches
  the PDF and fails, instead of letting the browser download it.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":18140,"specSha256":"19afb22122da5d39853064c21d88578a001fce06822352123f47342569ecea32","branch":"refs/heads/feature/proposal-pdf","head":"5e4d4a9c392fa5fee13d321af3752a372ffa8c20","baseRef":"refs/heads/main","baseCommit":"26f816091880d295edc8ffaf0bf1c3978ea87776","sourceTree":"a206033992f45b306ba6d2c8f9443507ed79e4c3","landing":"local-merge","absentOptional":[]} -->

## Findings

### 21d/F-52 [P2] closed - A milestone description longer than about 51 lines is cut off in the PDF and overprints the draft footer

**File:** app/pdfs/proposal_pdf.rb:223 (also app/pdfs/proposal_pdf.rb:221, app/views/admin/proposals/_milestone_fields.html.erb:31, spec/pdfs/proposal_pdf_spec.rb:120)
**Found:** 2026-12-14 by /audit independent (scope: current; lens: quality, tests)
**Why it matters:** `draw_table` puts each milestone description in one table cell that spans the row. prawn-table never splits a row across pages, so a row taller than a page runs past the bottom margin and the rest is dropped without an error. The description comes from a textarea that keeps line breaks, and its 2,000-character limit allows far more lines than fit on a page. A scratch render in the test environment (written only to the session scratchpad) used a description of 52 short lines (831 characters), and the PDF showed 51 of them. With 100 lines (999 characters) it still showed 51. The last line kept overprinted "Draft, not issued" on that page. The preview shows every line. This breaks step 3's "nothing is clipped" and the goal of covering every field the preview shows. The text goes missing silently from the client-facing document, and feature 22 will issue from the same renderer. A crafted request can send line breaks in an item description and get the same result: a 419-character, 60-line description showed 51 lines, after a blank page. The stress example uses a description with no line breaks, so it does not catch this. Normal content lays out correctly.
**Suggested fix:** In `draw_table`, give each line of a note its own spanning row, with the bottom border only on the last one, so prawn-table can break the description between pages. Collapse whitespace in item descriptions and milestone titles with `squish`, since the preview's table cells show them on one line anyway. Add a PDF example in which a 100-line milestone description shows every line. No current requirement is lost.
**Resolution:** Fixed in feature 21d step 6.
- `ProposalPdf#draw_table` now draws each line of a milestone description as its own muted row spanning the columns. Lines are split on CRLF, CR or LF; a blank line keeps its height with a no-break space; only the last line has the bottom border. prawn-table can now break a description between pages.
- Item descriptions and milestone titles are drawn `squish`ed onto one line.
- While repairing this, the note rows' zero top and bottom padding turned out to be overridden by the table's `cell_style` padding, which double-spaced the lines. Padding is now set on each cell instead.
- Covered by two examples in `spec/pdfs/proposal_pdf_spec.rb`:
  - "draws every line of a milestone description longer than a page, blank lines included (F-52)": 100 CRLF lines; all 90 non-blank lines come back in order across at least three pages, and the last page has the footer and Terms and conditions.
  - "draws a crafted multi-line item description or milestone title on one line (F-52)".
- Both examples fail against `a766229` and pass with the repair.
- A 100-line render read as page images: normal line spacing, blank-line gaps kept, the header repeated, the footer clear on all three pages. Awaiting re-review.
- Closed 2026-12-14 by /audit independent (fresh subagent, target 5e4d4a9). The re-review looked at `app/pdfs/proposal_pdf.rb:143-241` and the two new examples. Scratch renders in the test environment were written only to the session scratchpad.
  - A 100-line CRLF description gave 3 pages with all 90 non-blank lines in order. Read as page images: blank-line gaps kept, the header repeated on page 3, the footer clear on every page.
  - A 2,000-character description of 1,000 one-character lines gave 19 pages with all 1,000 lines, then the next milestone's two lines.
  - One 2,000-character line with no spaces wrapped onto 2 pages with every character drawn.
  - Descriptions of 100 lines separated by VT, FF, U+2028, U+2029, NEL or tab showed all 100 lines. Prawn treats only LF as a hard break, so these wrap as one paragraph and cannot make a row taller than a page.
  - The current spec file run against `a766229`'s renderer, loaded from the scratchpad under another class name, fails exactly the two F-52 examples (17 examples, 2 failures). On HEAD all 17 pass.
  - A sweep of 1 to 60 line items with two milestones, one of them with a note, never left a table header alone at the bottom of a page and never lost text.
  - The repair adds no new defect. The no-break space constant is a real U+00A0, the padding now set on each cell keeps the header and data rows at their previous size, and every PDF uses only the embedded Geist and Bricolage Grotesque fonts.

### 21d/F-53 [P3] closed - ADR-016 is now Accepted but still says every PDF is made in a background job and stored

**File:** docs/decisions.md:179
**Found:** 2026-12-14 by /audit independent (scope: current; lens: quality)
**Why it matters:** Step 5 marked ADR-016 Accepted, but its body still says "PDFs are generated in background jobs and stored as Active Storage attachments on the document record." Since 21d, a draft proposal's PDF is rendered inside the request on every download and never stored. The spec's goal, the owner decision that moved the job and the attachment to feature 22, and `docs/integrations.md` §5 all say so. The accepted decision record now contradicts the shipped behaviour, and a future reader could add a job or an attachment for drafts. The code is right; only the record drifts.
**Suggested fix:** Add one sentence to ADR-016, for example "Draft proposal PDFs are the exception: rendered on request, marked as drafts and never stored (21d)." No current requirement is lost.
**Resolution:** Fixed in feature 21d step 6. ADR-016 in `docs/decisions.md` now says issued documents' PDFs are generated in background jobs and stored as attachments (proposals from feature 22), and that draft proposal PDFs are the exception: rendered on request, marked as drafts and never stored (feature 21d). Awaiting re-review. Closed 2026-12-14 by /audit independent (fresh subagent, target 5e4d4a9). `docs/decisions.md:179-182` now limits the job and stored attachment to issued documents (proposals from 22) and names draft proposal PDFs as the exception. That matches the controller (rendered inside the request, never stored), `docs/integrations.md` §5 and the spec's goal. The edit changes no other ADR text.

## Independent review

**Status:** passed
**Target commit:** 5e4d4a9c392fa5fee13d321af3752a372ffa8c20
**Base commit:** 26f816091880d295edc8ffaf0bf1c3978ea87776
**Base ref:** main
**Spec hash:** 19afb22122da5d39853064c21d88578a001fce06822352123f47342569ecea32
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-12-13T13:47:38Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-13T13:56:14Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 --untracked-files=all`: pass (HEAD, merge base and spec hash match the request; only `review.md` and `findings.md` differ; spec tracked, no snapshot)
- `bundle exec rspec`: pass (1777 examples, 0 failures, no warnings)
- `bundle exec rspec spec/pdfs spec/requests/admin/proposals/pdfs_spec.rb spec/models/proposal_snapshot_spec.rb spec/requests/admin/proposals_spec.rb`: pass (108 examples, 0 failures)
- `bin/rubocop`: pass (372 files, no offenses)
- `bin/brakeman --no-pager`: pass (0 warnings, 0 errors)
- `bin/bundler-audit`: pass (no vulnerabilities; local advisory DB last updated 2026-12-10, not refreshed)
- `RAILS_ENV=test bin/rails zeitwerk:check`: pass
- `RAILS_ENV=test bin/rails runner` scratch renders and a 1-to-60-line layout sweep, output only in the session scratchpad: pass
- `bundle exec rspec <scratchpad>/headers_probe_spec.rb` (download headers and queries): pass
- `bundle exec rspec <scratchpad>/old_pdf_spec.rb` (current PDF spec against `a766229`'s renderer): 2 expected failures, exactly the two F-52 examples
- `pdftoppm`, `pdffonts`, `pdfinfo` on scratch PDFs: pass

## Evidence

- Reviewed the whole delta (24 files): `ProposalSnapshot`, `ProposalPdf`, `Admin::Proposals::PdfsController`, the route, the preview button, Gemfile and lockfile, vendored fonts and licences, the four docs, the build plan and all new or changed specs. The review followed the spec's Data / contracts, Build steps 1-6 and Notes for the AI.
- Authorization: `[ :admin, Proposal ], :show?` is checked before the lookup, then the proposal loads through `policy_scope`. The request spec covers 403 for staff without the flag (also for an unknown id), 404, the client 403 page and the signed-out redirect.
- Download headers: `application/pdf`, an attachment Content-Disposition with an RFC 5987 filename, `Cache-Control: max-age=0, private, must-revalidate` and `nosniff`. A download runs 8 SELECTs in total with nothing written: no audit row and no activity.
- Snapshot text is drawn literally. There is no `inline_format` in `app/`, and the markup example passes.
- The fonts are static TrueType files with no `fvar` table and OFL licences alongside. `pdffonts` shows only embedded Geist Regular, Geist Bold and Bricolage Grotesque Bold, with no Helvetica. The Title and Creator properties are set.
- The draft label: "Draft proposal" in the heading and "Draft, not issued" with "Page X of Y" on every page of every scratch render, which ran from 2 to 85 pages.
- Render time: 0.03-0.11 s for typical drafts, 0.47 s for a 1,000-line milestone description and 2.1 s for 500 lines of about 400 characters each. The spec accepts that drafts have no line limit.
- F-52 and F-53 were re-examined and closed. The evidence is in their ledger Resolution entries.
- Two observations were not recorded as findings, because the code follows the spec and the effect is harmless or needs unrealistic input:
  - `parameterize` keeps underscores, so `my_proposal v2` becomes `my_proposal-v2-draft.pdf`. The spec's note "only `[a-z0-9-]`" is slightly off, but the code implements its filename formula exactly.
  - An admin-entered agency address of about 50 lines or more pushes the header, and with it "Draft proposal", onto page 2. Every page still carries the draft footer.

## Findings

- F-52 [P2]: closed after re-review
- F-53 [P3]: closed after re-review
- F-26 [P3], F-51 [P3]: re-examined, still open (not part of this feature's contract)
- No new findings

## Remaining risk

- `/check` was not required and was not run: there was no running-app or browser download. Layout evidence comes from scratch renders read as page images, not from a browser.
- `bin/bundler-audit` used the local advisory database (last updated 2026-12-10) without a network refresh.
- Rendering runs inside the request with no line limit, as the spec accepts for drafts. Very large drafts, thousands of long lines, were not timed beyond 500 lines (2.1 s).
- The dashboard activity record (`blueprint/.state/run.json`) was not written, because this Phase B reviewer may write only `review.md` and `findings.md`.

## Try it now

Run or do:

1. Start the app with `bin/dev` and sign in at http://localhost:3000 as an administrator.
2. Open a proposal from http://localhost:3000/admin/proposals. If there are none yet, open any lead, click **Draft proposal**, add a line item, and save.
3. On the proposal's preview page, click **Download PDF**.

Expected:

The browser downloads a file named after the title, for example `clinic-booking-system-draft.pdf`, and you stay on the preview page. The PDF shows your agency name with **Draft proposal** at the top right, then the title, "Prepared for" with the recipient, your line items, and Subtotal, the tax line and Total. Every page footer reads "Draft, not issued" on the left and "Page 1 of N" on the right.

This proves:

The authorized download works, and the draft PDF is rendered from the proposal's current details and marked as a draft.
