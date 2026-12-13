# Feature: Proposal issue

**From build-plan:** feature 22a
**Build attempt:** 1
**Status:** verified
**Branch:** feature/proposal-issue

## Goal

Staff who manage proposals can issue a finished draft. Issuing gives it the
next `PRO-YYYY-NNNN` number. It stores an immutable snapshot of the terms with
their SHA-256 digest, and freezes the proposal. A background job then stores the
PDF rendered from that snapshot and emails it to the recipient. A lead at New,
Contacted or Qualified moves to Proposal Sent. This delivers P3-12 and the
stored-PDF part of P3-11. The signed review link, decisions, expiry and
revisions follow in 22b to 22d.

## In scope

- **Issue a draft** from its preview page, through a confirmation page at
  `/admin/proposals/:id/issue/new`, for everyone who can draft proposals
  (administrators and staff with `can_manage_leads`, `docs/authorization.md`).
- **What issuing needs** (owner decision, 2026-12-14):
  - an expiry date of today or later in the app time zone (Pacific/Auckland);
  - at least one line item;
  - a lead or client that isn't archived (the existing rule);
  - the draft's existing validations.

  The confirmation page lists every problem up front, links to the edit page,
  and offers no Issue button until they are fixed.
- **One locked issuing step**, `Crm::ProposalIssuance`
  (`docs/architecture.md` §6.3). Under the proposal's row lock it re-checks that
  the proposal is still a draft and can be issued. It then:
  - takes the number from `Documents::NumberAllocator` in the same transaction,
    so a refused or failed issue consumes no number;
  - sets `issued_at` and status `sent`;
  - stores the snapshot (`ProposalSnapshot`, now carrying the number) and its
    digest;
  - writes a `proposal.issued` audit row;
  - for a lead's proposal, adds a timeline entry, and moves the lead to Proposal
    Sent if it was at New, Contacted or Qualified (owner decision,
    2026-12-14). Negotiation, Won and Lost never change.

  After the commit it enqueues `GenerateDocumentPdfJob`.
- **Issued proposals are read-only.** The model refuses any change to an issued
  proposal's columns, lines and milestones. The edit page and the save redirect
  to the preview with an alert. The preview offers neither Edit nor Issue.
- **Stored PDF.** `GenerateDocumentPdfJob` renders `ProposalPdf` from the
  stored snapshot only and attaches it as the private `pdf` (`has_one_attached
  :pdf`, the default private service). It then has `ProposalMailer.issued`
  email it, once. A re-run neither attaches twice nor emails twice.
- **The email** goes to the proposal's recipient and is tracked in
  `email_deliveries` (ADR-018). It attaches the PDF, and its text comes from
  the snapshot. No review link yet; 22b adds it.
- **Downloading an issued proposal's PDF** from `/admin/proposals/:id/pdf`
  serves the stored file through a short-lived service URL (ADR-017). If the job
  hasn't stored it yet, the download renders the same document from the stored
  snapshot on request. Drafts keep 21d's behaviour.
- **The preview shows** the number and the issue date of an issued proposal,
  and the lead timeline shows "Issued proposal PRO-…".

## Out of scope

- The signed review link, the review page and `viewed` (22b).
- Accept or reject, `proposal_acceptances`, the accepted email and staff
  notifications (22c).
- Expiry, `ProposalExpiryJob`, `expired`, revisions and `revision_of_id`
  (22d). The status check allows every PRD status from this feature on, but the
  model's enum gains only `sent`.
- The `first_viewed_at`, `accepted_at`, `rejected_at` and `expired_at` columns:
  each arrives with its sub-feature.
- Resending, withdrawing or cancelling an issued proposal.
- A number column in proposal lists, an issue date on the PDF, a proposal link
  on the email-deliveries page, the client portal's proposals, and in-app
  notifications for issuing.
- Changing who can issue: issuing follows `Admin::ProposalPolicy#create?`.

## Build loop

`workflow.stepReview` is `feature` and `workflow.checkpointCommits` is
`disabled`. Build every step in order and check its box once its focused specs
pass. Run the full suite once after the last step, then present one review
packet. Issuing touches persisted shared data, a number sequence, an external
email and a lead's stage, so the configured independent review
(`when-sensitive`) applies. It needs an approved checkpoint commit before
`/complete`, which makes the final feature commit.

## Build steps

- [x] **1. Issue columns, frozen terms and the snapshot digest.**
  - **Migration** `AddIssueColumnsToProposals`:
    - `number` string, with a unique index where not null;
    - `issued_at` datetime;
    - `snapshot` jsonb;
    - `snapshot_digest` string;
    - `proposals_status_check` replaced to allow `draft`, `sent`, `viewed`,
      `accepted`, `rejected`, `expired`;
    - a new `proposals_issued_check`: `status = 'draft' OR (number IS NOT NULL
      AND issued_at IS NOT NULL AND snapshot IS NOT NULL AND snapshot_digest IS
      NOT NULL)`.
  - **`Proposal`:**
    - The enum becomes `draft` and `sent`, and `has_one_attached :pdf` is
      added.
    - An `:issue` validation context adds three base errors: "Add an expiry date
      before issuing.", "Change the expiry date to today or later before
      issuing." (expiry before `Date.current`) and "Add at least one line item
      before issuing." (no kept line).
    - Once the stored status isn't `draft`, any change other than `status` or
      `updated_at` adds the base error "An issued proposal can't be changed.".
      The issuing save itself is allowed, because its stored status is still
      `draft`.
    - `party_current` applies only while the stored status is `draft`, so
      archiving a party later never invalidates an issued proposal.
    - `update_draft` refuses a non-draft under its lock.
  - **`ProposalItem` and `ProposalMilestone`** become `readonly?` once their
    proposal's stored status isn't `draft`.
  - **`ProposalSnapshot`:**
    - `build` takes `"number"` from the proposal.
    - New `ProposalSnapshot.digest(snapshot)` returns the SHA-256 hex digest of
      canonical JSON: keys sorted at every level, `JSON.generate`.

  **Done when:**
  - `bin/rails db:migrate` updates `db/schema.rb` with both checks and the
    index.
  - The model specs pass for each issue rule and for today's date allowed.
  - Model specs show:
    - an issued proposal's update refused;
    - its lines and milestones raise `ActiveRecord::ReadOnlyRecord` on save and
      destroy;
    - an archived party leaves an issued proposal valid;
    - the database rejects a `sent` row without a number;
    - a snapshot digest is unchanged after the jsonb round trip
      (`proposal.reload.snapshot`) and after reordering keys.

- [x] **2. `GenerateDocumentPdfJob` and `ProposalMailer.issued`.**
  - **The job** takes the proposal (GlobalID only) and returns for a draft.
    Unless a PDF is attached, it attaches `ProposalPdf.new(proposal.snapshot).render`
    as `"#{number}.pdf"`, `application/pdf`, and raises if the attach fails. It
    then calls `ProposalMailer.deliver_issued(proposal)` unless an
    `EmailDelivery` exists for this proposal with mailer `ProposalMailer` and
    action `issued`. It discards on `ActiveJob::DeserializationError`.
  - **`ProposalMailer`** includes `TracksDelivery`.
    - `deliver_issued` calls `deliver_tracked_later(:issued, to:
      proposal.recipient_email, record: proposal)`.
    - The `issued` action attaches the stored PDF as `"#{number}.pdf"`. Its
      subject is `"Proposal #{number}: #{title.squish.truncate(80)}"`, taken
      from the snapshot.
    - The HTML and text bodies use the snapshot's recipient name, agency name,
      number, title, total with its currency code (`money`) and expiry date
      (long date format). They say the proposal is attached as a PDF, and
      offer the agency's email or phone for questions when the snapshot has
      them.
    - Escaped ERB only.
    - Add an Action Mailer preview if `spec/mailers/previews` holds them.
  - **Factory:** add a `:issued` trait for the job and mailer specs, built by
    the same update the service makes, with a sequence number.

  **Done when:**
  - Job specs show:
    - the attachment's text has the number and no "Draft";
    - its filename and content type are right;
    - a second run creates no second attachment and no second delivery;
    - a draft is skipped.
  - Mailer specs show the recipient, the subject, the attached PDF, the snapshot
    values, and that markup in a title is escaped.

- [x] **3. `Crm::ProposalIssuance`.**
  - `Crm::ProposalIssuance.new(proposal, actor:).call` returns `:issued`,
    `:already_issued` or `:invalid`, with errors left on the proposal.
  - Under `proposal.with_lock`:
    - Return `:already_issued` unless the proposal is a draft.
    - Return `:invalid` unless `valid?(:issue)`.
    - Assign the number, `issued_at`, status `sent`, the snapshot and the
      digest, then `save!`.
    - Write the `proposal.issued` audit row (`auditable` is the proposal; also
      its `client_organization`; metadata `number` and `snapshot_digest`).
    - For a lead's proposal:
      - create a `proposal` timeline entry (`actor`, `occurred_at` now, body the
        title, metadata `event: "issued"`, `proposal_id`, `number`);
      - then, if the stage is `new`, `contacted` or `qualified`, call
        `lead.change_stage("proposal_sent", by: actor)`, raising if it returns
        false.
  - After the block, on `:issued`, enqueue `GenerateDocumentPdfJob`. A queue
    that refuses the job is reported to `Rails.error` and the issue stands,
    following `Notifications::Notifier.enqueue`.

  **Done when:** service specs cover:
  - a lead proposal issued as `PRO-<year>-0001`, with the snapshot, digest,
    status, `issued_at`, the audit row, the timeline entry and the job enqueued;
  - the stage move from each of New, Contacted and Qualified;
  - no move from Negotiation, Won or Lost;
  - an organisation proposal, with no lead writes;
  - `:already_issued` changing nothing;
  - `:invalid` consuming no number (`DocumentSequence` unchanged);
  - an archived party refused;
  - an enqueue failure reported while the issue stands;
  - a `concurrency:` example in which two threads issue the same draft and
    exactly one number is used.

- [x] **4. Issuing from the admin screens.**
  - `Admin::ProposalPolicy#issue?` is `create?`.
  - Route: `resource :issue, only: %i[ new create ]` under the proposal's
    `scope module: :proposals`.
  - **`Admin::Proposals::IssuesController`** authorizes `[ :admin, Proposal ],
    :issue?` before any lookup, then loads through `policy_scope`. A non-draft
    redirects to the preview with the alert "This proposal has already been
    issued as PRO-…".
    - `new` shows the confirmation. Issuing gives the next number, freezes the
      details and emails the PDF to the recipient's name and email. A lead at
      an earlier stage moves to Proposal Sent. The page shows the total, the
      expiry date and the line count.
    - `new` lists problems in an alert (`role="alert"`) with an "Edit draft"
      link, and shows no submit button while there are any.
    - `create` calls the service:
      - `:issued` redirects (303) to the preview with the notice "Issued
        PRO-…. The PDF will be emailed to <email>.";
      - `:invalid` re-renders `new` with 422;
      - `:already_issued` redirects with the alert.
  - **Preview:**
    - shows "Issue proposal" for a draft the user can issue when the party isn't
      archived;
    - shows the number and "Issued <date>" for an issued proposal;
    - hides Edit unless the proposal is a draft.
  - **Editing an issued proposal:** `ProposalsController#edit` and `#update`
    redirect to the preview with the alert "Issued proposals can't be edited.".
    `update` also does this when the lock finds the proposal issued meanwhile.
  - **Timeline:** `LeadActivitiesHelper` titles a `proposal` entry "Issued
    proposal <number>" with the `doc` icon.

  **Done when:** request specs cover:
  - admin and staff with `can_manage_leads` see the confirmation and issue,
    with the redirect and notice;
  - staff without the flag get 403, including for an unknown id;
  - a client user gets 403, and a signed-out visitor goes to `login_path`;
  - an unknown id gets 404;
  - each problem shows on `new` with no button, and `create` answers 422;
  - an already issued proposal redirects;
  - the preview shows or hides Issue and Edit, and shows the number and issue
    date;
  - edit and update of an issued proposal redirect without saving;
  - the lead page shows the timeline entry and Proposal sent.

- [x] **5. Serving the stored PDF.**
  - For an issued proposal, `Admin::Proposals::PdfsController` redirects to
    `proposal.pdf.url(expires_in: 5.minutes, disposition: :attachment,
    filename: "#{number}.pdf")` with `allow_other_host: true`. It includes
    `ActiveStorage::SetCurrent` so the Disk service can build the URL.
  - When no PDF is attached yet, it sends `ProposalPdf.new(proposal.snapshot)`
    rendered on request with the same filename.
  - Drafts are unchanged.
  - Check that Active Storage's routes are drawn (the Disk service URL needs
    them) before relying on the redirect.

  **Done when:** request specs show:
  - an issued proposal with a stored PDF redirects to a short-lived service URL;
    following it returns the stored PDF bytes as an attachment named
    `PRO-….pdf`;
  - without a stored PDF it answers `application/pdf` with that name, the
    number in its text and no "Draft";
  - access rules are unchanged (403, 404, client and signed-out as in 21d);
  - the draft examples still pass.

- [x] **6. Docs.**
  - `docs/database-schema.md`: the proposals section says what 22a adds (the
    four columns, both checks, the index) and that 22b to 22d add the decision
    columns and `revision_of_id`.
  - `docs/authorization.md`: the proposals row adds issuing at
    `/admin/proposals/:id/issue/new` (22a).
  - `docs/architecture.md` §6.3: the issuing steps, including the lead stage
    rule.
  - `docs/integrations.md`:
    - §3 lists `ProposalMailer.issued`;
    - §5 describes the job: snapshot only, attaches once, then the email once,
      and the on-request fallback.

  **Done when:** the four docs match the code, and `bin/rubocop` and the full
  `bundle exec rspec` pass.

- [x] **7. Repair independent-review findings F-52 (P3) and F-53 (P3).** The
  owner asked for both on 2026-12-14, after the review of checkpoint `705ddc6`.
  - **F-52:** two examples cover the two guards that no spec reached:
    - `spec/jobs/generate_document_pdf_job_spec.rb`: an issued proposal that no
      longer passes validation (its `recipient_email` changed with
      `update_columns`) makes the job, run from its serialized arguments, raise
      "could not be stored". No attachment and no `email_deliveries` row are
      left.
    - `spec/requests/admin/proposals/issues_spec.rb`: a draft issued by someone
      else between the page's check and the service's lock answers 303 to the
      preview with the already-issued alert, and enqueues no
      `GenerateDocumentPdfJob`.
  - **F-53:** `docs/integrations.md` §5 writes the stored file name as
    `PRO-<year>-<number>.pdf` instead of with an ellipsis.

  **Done when:**
  - both new examples pass, and each fails when its guard is removed (the job's
    `or raise`, the controller's `:already_issued` branch);
  - `docs/` has no ellipsis character;
  - `bin/rubocop` and the full `bundle exec rspec` pass.

- [x] **8. Repair independent-review finding F-54 (P3).** The owner asked for
  it on 2026-12-14, after the review of checkpoint `8d7c20c`.
  - `Crm::ProposalIssuance#call` locks the proposal's lead, then its client,
    right after the draft check and before `valid?(:issue)`. The archived
    check then reads locked rows: an archive that commits first is refused as
    `:invalid` with the usual message, and one that starts later waits for the
    issue to commit. `record_on_lead` drops its own `lock!`. The lock order is
    proposal, lead, client.
  - Service examples archive the lead (at New and at Negotiation), or the
    organisation, just before the service locks it. Each expects `:invalid`
    with the restore message, a draft with no number, no `DocumentSequence`
    row, no audit row, no PDF job, and a lead whose stage and timeline are
    unchanged.
  - `docs/architecture.md` §6.3 says the lead and client are locked too.

  **Done when:** the new examples pass and fail when the party lock is removed,
  and `bin/rubocop` and the full `bundle exec rspec` pass.

- [x] **9. Repair independent-review finding F-55 (P3).** The owner asked for
  it on 2026-12-14, after the review of checkpoint `5041990`.
  - `EmailDelivery::NAMES` names `ProposalMailer#issued` "Proposal issued".
  - The email log's subtitle and empty state say "Emails about enquiries,
    follow-ups and proposals".
  - The model's fallback example uses a mailer with no name, and a request
    example shows a proposal's row titled "Proposal issued" with no link.

  **Done when:** the changed and new examples pass, the new ones fail without
  the name, and `bin/rubocop` and the full `bundle exec rspec` pass.

- [x] **10. Repair independent-review finding F-56 (P3).** The owner asked for
  it on 2026-12-14, after the review of checkpoint `35cf02d`.
  - `GenerateDocumentPdfJob` writes the PDF file before attaching it: it
    creates the blob (`ActiveStorage::Blob.create_after_unfurling!`), uploads
    the file (`upload_without_unfurling`), then attaches the blob. A failed
    write or a refused attach purges the blob and raises, so no attachment
    exists without its file. The next run, and the download's fallback, then
    behave as for a PDF not stored yet.
  - A job example fails the first file write, then expects a second run to
    store the PDF and queue one email. The F-52 example also expects no blob
    left behind.
  - `docs/integrations.md` §5 says the file is written before it is attached.

  **Done when:** the new example passes and fails with the old attach, and
  `bin/rubocop` and the full `bundle exec rspec` pass.

## Files / areas

- `db/migrate/*_add_issue_columns_to_proposals.rb`, `db/schema.rb`
- `app/models/proposal.rb`, `app/models/proposal_item.rb`,
  `app/models/proposal_milestone.rb`, `app/models/proposal_snapshot.rb`
- `app/services/crm/proposal_issuance.rb` (new `Crm::` namespace)
- `app/jobs/generate_document_pdf_job.rb`
- `app/mailers/proposal_mailer.rb`, `app/views/proposal_mailer/issued.html.erb`,
  `app/views/proposal_mailer/issued.text.erb`
- `app/policies/admin/proposal_policy.rb`
- `app/controllers/admin/proposals/issues_controller.rb`,
  `app/views/admin/proposals/issues/new.html.erb`
- `app/controllers/admin/proposals_controller.rb`,
  `app/controllers/admin/proposals/pdfs_controller.rb`
- `app/views/admin/proposals/show.html.erb`, `app/helpers/lead_activities_helper.rb`
- `config/routes.rb`
- `spec/factories/proposals.rb`; specs under `spec/models`, `spec/services/crm`,
  `spec/jobs`, `spec/mailers`, `spec/requests/admin/proposals`,
  `spec/requests/admin/proposals_spec.rb`, `spec/requests/admin/leads_spec.rb`
- `docs/database-schema.md`, `docs/authorization.md`, `docs/architecture.md`,
  `docs/integrations.md`

## Data / contracts

- **Number:** `Documents::NumberAllocator.call(:proposal)`, giving
  `PRO-<year>-NNNN` for the calendar year in Pacific/Auckland (ADR-014). It is
  unique where not null, and assigned only inside the issuing transaction.
- **Snapshot:** `ProposalSnapshot.build(proposal)` taken after `valid?(:issue)`
  under the lock, so its totals are the ones being saved. It has string keys and
  JSON values only, plus `"number"`. It is stored in `snapshot` (jsonb) and never
  changed afterwards (ADR-013).
- **Digest:** `ProposalSnapshot.digest(snapshot)`, the SHA-256 hex (64
  characters) of `JSON.generate` over the snapshot with hash keys sorted
  recursively. The same digest must come back from the stored jsonb, which
  reorders keys. 22c compares the recipient's posted digest with it.
- **Status:** `draft` → `sent` at issue. `issued_at` is the issue time.
- **Audit:** action `proposal.issued`, actor the issuer, `auditable` the
  proposal, `client_organization` the proposal's (nil for a lead), visibility
  `internal`, metadata `{ "number", "snapshot_digest" }`. It never holds
  recipient details.
- **Timeline** (lead proposals only): kind `proposal`, body the proposal title,
  metadata `{ "event" => "issued", "proposal_id", "number" }`, `occurred_at`
  the issue time. The stage change is written after it, with its own later
  time, so it sorts above it (`occurred_at desc, created_at desc`).
- **PDF:** `pdf` attachment on the default private service, filename
  `PRO-….pdf`, content type `application/pdf`. It is rendered only from
  `proposal.snapshot`, and served only through the authorized controller.
- **Email:** `ProposalMailer#issued`, tracked in `email_deliveries` with
  `record` the proposal. To `recipient_email`. Subject `Proposal <number>:
  <title squished, at most 80 characters>`. The PDF is attached. At most one
  delivery per proposal, enforced by the job's existence check.
- **Responses:**
  - `GET .../issue/new` answers 200;
  - `POST .../issue` answers 303 to the preview, or 422 with the problems;
  - an already-issued proposal redirects to the preview with an alert;
  - 403 before lookup for staff without the flag, 404 for an unknown id.

## Testing

- **Model:** issue context rules, today allowed, frozen columns, read-only lines
  and milestones, archived party after issue, the database check, and digest
  stability.
- **Service:** every outcome listed in step 3, including the concurrency example
  (`spec/support/concurrency.rb`; name every table it writes).
- **Job and mailer:** as in step 2.
- **Requests:** as in steps 4 and 5.
- No system spec: issuing is a server-rendered page and form with no
  JavaScript, so request specs cover it.
- Final gate: `bin/rubocop` and `bundle exec rspec`, which needs the Tailwind
  build first, as in CI.

## Notes for the AI

- Follow the existing patterns:
  - the controller's `authorize` before lookup, then `policy_scope`;
  - `Lead#change_stage` for the stage move;
  - `TracksDelivery#deliver_tracked_later` and `tracked_mail` for the email;
  - `Notifications::Notifier.enqueue` for reporting a queue failure;
  - `AuditLog.record!`.
- Attaching the PDF saves the proposal. That is why `party_current` must skip
  issued proposals, and why the frozen-columns rule ignores a save with no
  column changes.
- Never pass `inline_format` to Prawn. Snapshot and email text render escaped.
- The confirmation page is the only way to issue. There is no `data-turbo-confirm`
  shortcut, because the page lists problems before anything is sent.
- `Date.current` is in the app time zone (Pacific/Auckland), which is the
  "today" for the expiry rule.
- Don't add `viewed` or `expired` to the enum or the badge map. 22b and 22d do
  that when those statuses become reachable.
- Job arguments carry only the proposal's GlobalID. Never put recipient details
  in job arguments or logs.
- The baseline before this feature: `bundle exec rspec` 1777 examples, 0
  failures, on `main` at `6f1104b` (21d's completion run, same tree).


<!-- blueprint:completion {"schemaVersion":2,"specBytes":23487,"specSha256":"5f5335ce1a949e297e5901466776b43b58c4788f42ae564f5c18420ea1a23279","branch":"refs/heads/feature/proposal-issue","head":"3e63c3c95c92e46f37a17c0fe159be88c7b5a971","baseRef":"refs/heads/main","baseCommit":"6f1104b38478769a10fb4895b1ba840c953261ec","sourceTree":"074a4ff3335266e481c6e09be9036699e33fcb63","landing":"local-merge","absentOptional":[]} -->

## Findings

### 22a/F-52 [P3] closed - No spec fails when the PDF job's refusal on a failed attach, or the issue page's already-issued answer to a race, is removed

**File:** app/jobs/generate_document_pdf_job.rb:15 (also app/mailers/proposal_mailer.rb:17, app/controllers/admin/proposals/issues_controller.rb:22, spec/jobs/generate_document_pdf_job_spec.rb:1, spec/requests/admin/proposals/issues_spec.rb:1)
**Found:** 2026-12-14 by /audit independent (scope: current; lens: tests)
**Why it matters:** Spec step 2 says the job "raises if the attach fails". That raise is the only thing that keeps the email from going out without its PDF, because `ProposalMailer#issued` attaches `@proposal.pdf.download`, which gives nil rather than failing when nothing is stored. The committed code is correct: in a scratch job probe (outside the repo), an issued proposal made unsaveable with `update_columns` made the job raise, with no attachment and no `email_deliveries` row. A scratch mutation, loaded only into the test process, removed the `or raise`. All 70 examples in the job, mailer, issuance and proposal issue and PDF request specs still passed. The same probe then created a delivery, the email job marked it sent with no stored PDF behind the attachment, and a re-run of the job added nothing, so the recipient's copy could not be repaired by running it again. Separately, `IssuesController#create` answers `:already_issued` (a draft issued by someone else between the before_action and the service's lock) with a 303 to the preview and the already-issued alert, as the spec asks. No request spec reaches that branch, because the before_action already redirects a proposal issued before the request. With the branch removed by a second scratch mutation, all 131 examples in the proposal request and issuance specs still passed, and a race probe then got a 422 confirmation page that still offered "Issue and email". Both behaviours are correct today, but a later refactor could drop either guard and the suite would not notice.
**Suggested fix:** Add a job example that makes the issued proposal fail validation (for example `proposal.update_columns(recipient_email: "not-an-email")`), runs the job through `perform_later` and `perform_enqueued_jobs`, and expects the "could not be stored" error, no attachment and no `EmailDelivery`. Add a request example that issues the proposal with `update_all` just before the service's lock, in the way the "refuses a save that finds the proposal issued under its lock" example in `spec/requests/admin/proposals_spec.rb` does for edits, and expects the 303 to the preview with the already-issued alert and no `GenerateDocumentPdfJob` enqueued. No current requirement is lost.
**Resolution:** Fixed in feature 22a step 7.
- `spec/jobs/generate_document_pdf_job_spec.rb`, "raises, storing nothing and emailing no one, when the PDF cannot be stored (F-52)": the issued proposal's `recipient_email` is changed with `update_columns`, the job runs from its serialized arguments through `perform_enqueued_jobs`, and it raises "could not be stored" with no attachment, no `email_deliveries` row and no job queued.
- `spec/requests/admin/proposals/issues_spec.rb`, "sends a draft issued by someone else meanwhile back to its preview, queuing nothing (F-52)", for admin and staff with `can_manage_leads`: the proposal is issued with `update_all` just before the service's lock, and the answer is a 303 to the preview with "This proposal has already been issued as PRO-2026-9999.", no `GenerateDocumentPdfJob`, no `proposal.issued` audit row and no number used.
- With the job's `or raise` removed from a temporary copy, the job spec fails exactly the new example (9 examples, 1 failure). With the controller's `:already_issued` branch removed, the issue request spec fails exactly the two new examples (23 examples, 2 failures). Both files were restored to the checkpoint afterwards. No product code changed.

Closed 2026-12-14 by /audit independent (fresh subagent, target 8d7c20c). Re-reviewed both new examples (`spec/jobs/generate_document_pdf_job_spec.rb:52`, `spec/requests/admin/proposals/issues_spec.rb:117`) and the guards they pin (`app/jobs/generate_document_pdf_job.rb:15-16`, `app/controllers/admin/proposals/issues_controller.rb:22-23`), which are unchanged. Two scratch mutations (outside the repo, loaded only into the test process with `rspec -r`, then deleted) reproduced the repair's evidence: the job without `or raise` fails only the new job example (9 examples, 1 failure), and the controller without the `:already_issued` branch fails only the two new request examples (23 examples, 2 failures). Unmutated, both files pass (32 examples, 0 failures). The repair changed only spec files, and the new examples clean up after themselves: the request example's `update_all` and the job example's `update_columns` run inside the transactional test, and the full suite leaves the test database empty.

### 22a/F-53 [P3] closed - The integrations doc brings the ellipsis character into the docs

**File:** docs/integrations.md:315 (also docs/integrations.md:322)
**Found:** 2026-12-14 by /audit independent (scope: current; lens: quality)
**Why it matters:** `blueprint/context/coding-standards.md` (Writing) asks generated content, docs included, to avoid the ellipsis character. Before this feature no file under `docs/` contained one. Step 6's job and download bullets in §5 write the stored file name as `PRO-` followed by an ellipsis and `.pdf`, twice. The meaning is clear; only the written standard and the local pattern drift.
**Suggested fix:** Write the name as a pattern or an example in both places, for example `PRO-<year>-<number>.pdf` or `PRO-2026-0001.pdf`. No current requirement is lost.
**Resolution:** Fixed in feature 22a step 7. `docs/integrations.md` §5 now writes the stored file name as `PRO-<year>-<number>.pdf` in both places, and no file under `docs/` contains the ellipsis character (U+2026).

Closed 2026-12-14 by /audit independent (fresh subagent, target 8d7c20c). `docs/integrations.md:315` and `:322` write `PRO-<year>-<number>.pdf`, a search for U+2026 under `docs/` finds nothing, and no file this feature changed in `app/`, `spec/`, `config/`, `db/` or `docs/` contains an ellipsis, em dash or en dash. The repair changed only those two lines.

### 22a/F-54 [P3] closed - A lead archived while its proposal is being issued is checked before it is locked

**File:** app/services/crm/proposal_issuance.rb:22 (also app/services/crm/proposal_issuance.rb:49-55)
**Found:** 2026-12-14 by /audit independent (scope: current; lens: quality, security)
**Why it matters:** The spec requires a lead or client that isn't archived, re-checked under the issuing lock. `call` locks only the proposal, then `valid?(:issue)` reads the lead's archived state without a lock. The lead is locked later, in `record_on_lead`, after the number, snapshot and audit row are written. The comment at line 54 says "An archived lead was refused before the issue, so a refusal here is a bug". That is not true when another staff member archives the lead between the two reads. A scratch probe (outside the repo, then deleted) archived the lead just before `lead.lock!`. For a lead at New, `change_stage` refused and the service raised `ActiveRecord::RecordInvalid`. The controller does not rescue that, so the user gets a 500 page, although the whole issue rolls back and no number is used. For a lead at Negotiation, the service returned `:issued` and the proposal was numbered for a lead that was now archived. Under Postgres READ COMMITTED, `lock!` sees an archive committed by another transaction, so real concurrency gives the same results. The window is milliseconds, both actions are staff-only, and an issued proposal on an archived lead is a state the app already allows when a lead is archived after the issue. So the effect is a rare error page and a rule checked out of order, not data loss.
**Suggested fix:** In `Crm::ProposalIssuance#call`, lock the party right after the draft check and before `valid?(:issue)`, for example `(proposal.lead || proposal.client_organization).lock!`. The archived check then reads the locked row. A lead or client archive that commits first is refused as `:invalid` with the normal message, and one that starts later waits for the issue to commit. `record_on_lead` then needs no second `lock!`, and its comment becomes true. The lock order stays proposal, then party, as today, and no other code path locks them in the reverse order. Add a service example that archives the lead just before the service locks it (for example, by wrapping `Lead#lock!` the way this probe did) and expects `:invalid`, no `DocumentSequence` row and the lead's stage unchanged. No current requirement is lost.
**Resolution:** Fixed in feature 22a step 8.
- `Crm::ProposalIssuance#call` now locks the proposal's lead, then its client (`lock_parties`), right after the draft check and before `valid?(:issue)`, so the archived check reads locked rows. `record_on_lead` no longer takes its own `lock!`, and its comment now says the lead is still locked from `lock_parties`. The lock order is proposal, lead, client. `docs/architecture.md` §6.3 says the lead and client are locked too.
- Covered by three examples in `spec/services/crm/proposal_issuance_spec.rb`, each wrapping `lock!` so the party is archived just before the service locks it: "refuses a draft whose lead at New is archived just before the issue locks it (F-54)", the same at Negotiation, and "refuses an organisation's draft whose client is archived just before the issue locks it (F-54)". Each expects `:invalid` with the restore message, a draft with no number or snapshot, no `DocumentSequence` row, no `proposal.issued` audit row and no PDF job; the lead examples also expect the stage and an empty timeline.
- With the `lock_parties` call removed from a temporary copy, exactly those three examples fail (19 examples, 3 failures). The service was restored afterwards.

Closed 2026-12-14 by /audit independent (fresh subagent, target 5041990). `Crm::ProposalIssuance#call` calls `lock_parties` (`app/services/crm/proposal_issuance.rb:23`) after the draft check and before `valid?(:issue)`, so `party_current` reads the locked lead or client. `record_on_lead` (line 57) no longer locks, and the comment at line 63 that a refusal there is a bug now holds. The lock order is proposal, lead, client, and no other code path locks a lead or client and then a proposal: `Proposal#update_draft` locks only the proposal, and `Lead#change_stage`, `#assign`, `#archive!` and `ClientOrganization#archive!` touch no proposal. The new lock therefore adds no deadlock cycle. `docs/architecture.md` §6.3 says the lead and client are locked too. A scratch mutation (outside the repo, loaded only into the test process with `rspec -r`, then deleted) made `lock_parties` a no-op. Exactly the three F-54 examples failed (19 examples, 3 failures). Unmutated, all 19 pass. Scratch probes also issued proposals with an amount-split schedule and a percentage schedule with a remainder, and both stored their PDF. The repair introduced no new defect.

### 22a/F-55 [P3] closed - The email log titles the issued-proposal email "ProposalMailer#issued" and still says it lists only enquiry and follow-up emails

**File:** app/models/email_delivery.rb:7 (also app/views/admin/email_deliveries/index.html.erb:7 and :58, spec/models/email_delivery_spec.rb:37)
**Found:** 2026-12-14 by /audit independent (scope: current; lens: quality)
**Why it matters:** Feature 22a makes `ProposalMailer#issued` a real tracked email. Every issue writes an `email_deliveries` row, and the administrator's email log titles each row with `EmailDelivery#display_name`. `NAMES` covers only the two enquiry emails and the follow-up reminder, so the fallback shows the class and method name. A scratch request probe (outside the repo, then deleted) issued a proposal, ran `GenerateDocumentPdfJob` and opened `/admin/email-deliveries`. The card heading read "ProposalMailer#issued", under the subtitle "Emails about enquiries and follow-ups, newest first.", and the empty state says the same. 20/F-47 fixed this exact defect for the follow-up reminder. The example at `spec/models/email_delivery_spec.rb:37` was written before `ProposalMailer` existed, to show the fallback for an unknown mailer, and it now pins the developer name of a real email. The spec puts only a proposal link on this page out of scope, not its name or description. Delivery, status and recipient show correctly.
**Suggested fix:** Add a readable name such as `"ProposalMailer#issued" => "Proposal issued"` to `EmailDelivery::NAMES`. Point the fallback example in `spec/models/email_delivery_spec.rb` at a mailer with no name, for example `mailer: "OtherMailer", action: "other"`. Reword the subtitle and empty state to cover proposals, for example "Emails about enquiries, follow-ups and proposals", and update `spec/requests/admin/email_deliveries_spec.rb:29` and `:85`. Add a request example, like the reminder one at line 50, showing that a proposal row has the readable name and no link. No current requirement is lost.
**Resolution:** Fixed in feature 22a step 9.
- `EmailDelivery::NAMES` names `ProposalMailer#issued` "Proposal issued". The email log's subtitle reads "Emails about enquiries, follow-ups and proposals, newest first.", and its empty state "Emails about enquiries, follow-ups and proposals appear here once they are queued."
- `spec/models/email_delivery_spec.rb` expects "Proposal issued" and moves the fallback example to `OtherMailer#other`. `spec/requests/admin/email_deliveries_spec.rb` uses `OtherMailer#other` for its unnamed row, checks the new subtitle and empty state, and adds "names an issued proposal's email, without a link to its proposal".
- With the new name removed from a temporary copy, exactly the model example and the new request example fail (17 examples, 2 failures). The model was restored afterwards.

Closed 2026-12-14 by /audit independent (fresh subagent, target 35cf02d). `EmailDelivery::NAMES` (`app/models/email_delivery.rb:10`) names `ProposalMailer#issued` "Proposal issued", and the email log's subtitle and empty state (`app/views/admin/email_deliveries/index.html.erb:7` and `:58`) read "Emails about enquiries, follow-ups and proposals". `spec/models/email_delivery_spec.rb:37-38` expects the new name and keeps the fallback on `OtherMailer#other`, and `spec/requests/admin/email_deliveries_spec.rb:61` shows a proposal's row titled "Proposal issued" with no link. A scratch mutation (outside the repo, loaded only into the test process with `rspec -r`, then deleted) removed the name from `NAMES`. Exactly those two examples failed (17 examples, 2 failures). Unmutated, both files pass (17 examples, 0 failures). The repair changed only those four files, and the page still reads only `record_type` for its links, so no row loads its record. The repair introduced no new defect.

### 22a/F-56 [P3] closed - A PDF whose file write fails is still treated as stored, so no re-run stores or emails it, and the download answers 404

**File:** app/jobs/generate_document_pdf_job.rb:12 (also app/jobs/generate_document_pdf_job.rb:14, app/controllers/admin/proposals/pdfs_controller.rb:19)
**Found:** 2026-12-14 by /audit independent (scope: current; lens: quality)
**Why it matters:** The spec asks that a re-run of the job "neither attaches twice nor emails twice", and that the download render the snapshot on request while the job "hasn't stored it yet". Both depend on `proposal.pdf.attached?`, which reads the attachment rows. Active Storage commits those rows in the proposal's save, then writes the file in an after-commit callback. If the write fails, the job raises as the spec asks, but the rows stay. A scratch probe (outside the repo, then deleted) made the first file write raise `Errno::ENOSPC`, and the results were:
- The first run raised. It left `pdf.attached?` true, no file on the service, and no `email_deliveries` row.
- A second run skipped the attach and wrote nothing. It queued the email, whose job failed with `ActiveStorage::FileNotFoundError` and marked the row failed. Because that row now exists, no later run sends the email.
- The download answered 302 to a service URL that answered 404, instead of rendering from the snapshot.

The recipient never gets the proposal, and staff can't download it. Only a console repair recovers: purge the attachment, delete the failed row, then run the job again. The snapshot is intact, so nothing is lost. The trigger is a failed storage write, such as a full or failing disk on today's Disk service, or a network error on a cloud service later. The case is rare.
**Suggested fix:** Upload before attaching, so an attachment exists only once its file does. In the job, create the blob with `ActiveStorage::Blob.create_and_upload!(io:, filename:, content_type: "application/pdf", identify: false)`, which saves the blob row and then writes the file without attaching anything. Then attach that blob with `proposal.pdf.attach(blob)`. If the attach is refused, purge the blob before raising. A failed write then raises before any attachment row exists. The next run, and the download's fallback, then behave as for a PDF not stored yet. Add a job example that fails the first file write, then expects a second run to store the PDF and queue one email. No current requirement is lost.
**Resolution:** Fixed in feature 22a step 10.
- `GenerateDocumentPdfJob#store_pdf` writes the file before attaching it: `ActiveStorage::Blob.create_after_unfurling!`, then `upload_without_unfurling`, then `proposal.pdf.attach(blob)`. These are the two halves of `create_and_upload!`, which in Rails 8.1 saves the blob row before the upload; keeping the blob lets the job purge it when the write fails or the attach is refused, then re-raise. No attachment exists without its file, so the next run, and the download's fallback, behave as for a PDF not stored yet. `docs/integrations.md` §5 says so.
- `spec/jobs/generate_document_pdf_job_spec.rb`, "stores the PDF and emails it on the next run when writing the file fails (F-56)": the first `upload` on the service raises `Errno::ENOSPC`. The first run raises with no attachment, no blob and no `email_deliveries` row; the second stores a readable PDF and queues the email once. The F-52 example now also expects no blob left behind.
- With the old direct attach restored in a temporary copy, exactly the new example fails (10 examples, 1 failure). The job was restored afterwards.

Closed 2026-12-14 by /audit independent (fresh subagent, target 3e63c3c). `GenerateDocumentPdfJob#store_pdf` (`app/jobs/generate_document_pdf_job.rb:22-33`) saves the blob row, writes the file, then attaches the blob, and on any error purges the blob and re-raises. In the installed Rails 8.1.4.1 these are the same two calls `create_and_upload!` makes (`create_after_unfurling!`, then `upload_without_unfurling`). `Blob#purge` does nothing once an attachment row references the blob, because it rescues `InvalidForeignKey`, so an error raised after the attach commits never deletes a stored file. A failed write therefore leaves no attachment, and `pdf.attached?` reads false until a run stores the file. The job's re-run check (line 13) and the download's fallback check (`app/controllers/admin/proposals/pdfs_controller.rb:19`) both read it. A scratch mutation (outside the repo, loaded only into the test process with `rspec -r`, then deleted) put back the pre-repair direct attach. Exactly the new F-56 example failed (10 examples, 1 failure). Unmutated, the job spec passes (10 examples, 0 failures). Scratch probes (outside the repo, transactional, files purged) issued two proposals. One was an organisation's, with an amount schedule, tax and non-ASCII text. The other was a lead's, with a percentage schedule whose last milestone takes the remainder. Each stored its PDF on the first run, gave the stored digest back from the jsonb copy, and emailed the stored bytes once. The repair changed only the job, its spec and `docs/integrations.md` §5, which now says the file is written before it is attached. The repair introduced no new defect.

## Independent review

**Status:** passed
**Target commit:** 3e63c3c95c92e46f37a17c0fe159be88c7b5a971
**Base commit:** 6f1104b38478769a10fb4895b1ba840c953261ec
**Base ref:** main
**Spec hash:** 5f5335ce1a949e297e5901466776b43b58c4788f42ae564f5c18420ea1a23279
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** claude-opus-5-5
**Requested execution:** automatic
**Requested at:** 2026-12-13T16:03:05Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-13T16:18:15Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `6f1104b38478769a10fb4895b1ba840c953261ec..3e63c3c95c92e46f37a17c0fe159be88c7b5a971` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 --untracked-files=all`: pass (HEAD, merge base and spec hash match the request; only `blueprint/context/review.md` and `blueprint/context/findings.md` differ from the target)
- `bin/rails tailwindcss:build`: pass
- `bundle exec rspec`: pass (1876 examples, 0 failures)
- `RAILS_ENV=test bin/rails runner` (row count of every table after the suite): pass (no rows in any table)
- `bin/rubocop`: pass (382 files inspected, no offenses detected)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- Scratch mutation outside the repo, `bundle exec rspec -r <scratch>/old_attach.rb spec/jobs/generate_document_pdf_job_spec.rb` (pre-repair direct attach put back): failed as expected (10 examples, 1 failure, only the F-56 example); unmutated `bundle exec rspec spec/jobs/generate_document_pdf_job_spec.rb`: pass (10 examples, 0 failures)
- Scratch probe spec outside the repo (`bundle exec rspec <scratch>/probe_spec.rb`): pass (3 examples, 0 failures)

## Evidence

- Reviewed the whole `6f1104b..3e63c3c` delta across its five commits (41 files): the migration and schema, `Proposal`, `ProposalItem`, `ProposalMilestone`, `ProposalSnapshot`, `EmailDelivery`, `Crm::ProposalIssuance`, `GenerateDocumentPdfJob`, `ProposalMailer` and both templates, the policy, the issues, PDFs and proposals controllers, the views, the helper, routes, the factory, every new or changed spec, the four docs and the build plan. Also read the collaborators: `TracksDelivery`, `Notifications::Notifier.enqueue`, `Documents::NumberAllocator`, `Lead#change_stage`, `LeadActivity::KINDS`, `Admin::ProposalForm`, `StatusBadgeHelper`, `ProposalPdf`, and the installed Active Storage `Blob` and `Attached::One`.
- Authorization: `IssuesController` authorizes `[ :admin, Proposal ], :issue?` before any lookup, then loads through `policy_scope`. `issue?` is `create?`. Request specs cover admin, staff with and without `can_manage_leads`, client users, signed-out visitors, unknown ids and both race branches. Issuing is a `button_to` POST under the default forgery protection.
- Integrity: the number, issue time, snapshot, digest, audit row, timeline entry and stage move are all written under `proposal.with_lock`. The lock order is proposal, lead, client, document sequence, and no code path locks a lead or client and then a proposal. The DB check `proposals_issued_check` and the partial unique index back the model. Strong parameters never permit `status`, `number`, `snapshot`, `snapshot_digest` or `issued_at`. Issued proposals refuse column changes; their lines and milestones are read-only.
- Snapshot and digest: the digest is built over keys sorted at every level. Scratch probes confirmed it is unchanged after the jsonb round trip, for an amount schedule with tax and non-ASCII text and for a percentage schedule whose last milestone takes the remainder. Both proposals stored their PDF and emailed the stored bytes once.
- Escaping and privacy: the email and issue page use escaped ERB only. The subject is squished and truncated, and the spec shows no Bcc header can be injected. Job arguments carry only the GlobalID. The audit metadata holds only the number and the digest.
- Stored PDF: the download redirects to a five-minute Disk service URL (`ActiveStorage::SetCurrent`), and the spec follows it and sees it expire. Until the PDF is stored, the download renders it from the snapshot. `allow_other_host` applies only to the server-built blob URL.
- Performance: the issue page and the PDF download preload what they read. The job's delivery check uses `index_email_deliveries_on_record`. The timeline helper reads metadata only. `readonly?` loads the parent only on writes, through `inverse_of`.
- Tests: no focused, skipped or pending examples in the changed specs. The concurrency example cleans up after itself; the test database was empty after the full suite. F-56 re-examined and closed on the mutation and probe evidence above.
- Writing standard: no em dash, en dash or ellipsis in any added line outside the two evidence files. Inline styles in the email HTML follow the existing mailer templates.

## Findings

- None new.
- F-56 [P3] re-examined and closed: the repair stores the file before attaching it, and a mutation that puts back the old attach fails only the new example.
- F-26, F-49, F-51 [P3] re-examined against this delta and left open; none blocks.
- No P0 or P1 finding is `open` or `fixed`.

## Remaining risk

- Check was not run (not required). No browser or running-app evidence was inspected; the spec covers issuing with request specs only.
- `GenerateDocumentPdfJob` has no `retry_on`, and Mission Control arrives only in P8. After a storage error, the recipient's email waits for a manual re-run of the job; the download renders from the snapshot meanwhile. `docs/integrations.md` §6.3 asks for `retry_on` on transient errors, but nothing this job does is transient on today's Disk service.
- If the PDF job cannot be enqueued, the issue stands and the error is reported to `Rails.error`, as the spec chose. The notice still says the PDF will be emailed, and nothing enqueues the job again.
- The job uses two `:nodoc:` Active Storage methods (`create_after_unfurling!`, `upload_without_unfurling`). A Rails upgrade that renamed them would fail the job specs.
- The frozen-terms rule is enforced in the model. `update_columns` or `update_all` would bypass it, although no app code uses them on proposals. By design `status` stays changeable after issue, so code could still set an issued proposal back to draft.
- `bin/bundler-audit` and `bin/importmap audit` were not run, because they need network access to be current. No Gemfile or importmap change is in this delta.
- Concurrency is shown only by the two-thread spec example; no load test was run.

## Try it now

Run or do:

1. Start the app with `bin/dev`, then sign in at http://localhost:3000/login as `admin@example.test` with password `development-only-password`. The sign-in code arrives at http://localhost:3000/letter_opener.
2. From http://localhost:3000/admin/leads, open a lead at New, Contacted or Qualified and click **Draft proposal**. Fill in the recipient and title, an **Expiry date** of today or later and one line item, then click **Save draft**.
3. On the proposal's preview, click **Issue proposal**. Check the confirmation page, then click **Issue and email**.
4. Open http://localhost:3000/letter_opener. If the email isn't there yet, refresh after a few seconds.

Expected:

- You're back on the preview with the notice "Issued PRO-2026-NNNN. The PDF will be emailed to <recipient email>." Under the title it reads "PRO-2026-NNNN · Issued <today's date>", with a **Sent** badge and no **Edit** or **Issue proposal** button. NNNN is the next number in your development database: 0001 if nothing has been issued yet.
- `/letter_opener` has an email to the recipient with the subject "Proposal PRO-2026-NNNN: <title>" and `PRO-2026-NNNN.pdf` attached. The PDF has the number in its heading and no "Draft" marks.
- The lead's stage is now **Proposal sent**, and its activity lists "Issued proposal PRO-2026-NNNN".

This proves:

Issuing numbers and freezes the draft. The background job stores the PDF from the issued snapshot and emails it to the recipient, and the lead moves to Proposal sent.
