# Feature: Enquiry emails and delivery log

**From build-plan:** feature 16b
**Build attempt:** 1
**Status:** verified
**Branch:** feature/enquiry-emails-and-delivery-log

## Goal

When a website enquiry is saved, TechDrive emails the visitor a short
acknowledgement and emails the agency a new-enquiry notification. In production
both go through Resend in the background, with retries. Every send is recorded
in `email_deliveries`, and administrators can read that log in `/admin`. A
failed email never loses the stored enquiry (PRD §4.5 and §14, ADR-018,
`docs/integrations.md` §3, `docs/architecture.md` §6.1).

## In scope

- **Resend setup (P2-15).**
  - Add the `resend` gem. Production sets `config.action_mailer.delivery_method = :resend`.
    `config/initializers/resend.rb` sets `Resend.api_key = ENV["RESEND_API_KEY"]`.
  - Production refuses to boot without `RESEND_API_KEY` or
    `ADMIN_NOTIFICATION_EMAIL`. Follow the existing `APP_HOST` and `MAIL_FROM`
    checks in `config/environments/production.rb`: same `SECRET_KEY_BASE_DUMMY`
    exception, same message style.
  - Development keeps `:file` delivery and test keeps `:test`. Nothing outside
    production calls Resend.
- **Delivery log table and model.** `email_deliveries` and `EmailDelivery`
  (see Data / contracts).
- **Tracked delivery (P2-15, P2-16).** A `TracksDelivery` mailer concern
  (`app/mailers/concerns/tracks_delivery.rb`), used only by `EnquiryMailer` for now.
  - **Enqueue:** `deliver_tracked_later(action, to:, record:)` creates a `queued`
    row, then enqueues the mail with `with(delivery: row).public_send(action).deliver_later`.
    The job's arguments hold only the row's Global ID, so job log lines carry
    no personal data.
  - **Send:** the action builds the mail only while its row is `queued`. A job
    re-run for a row that is already `sent` or `failed` sends nothing and
    changes nothing. The recipient is the row's `recipient`. The message
    carries the Resend idempotency key `email-delivery/<row id>`, so a retry
    after a timeout cannot send the same email twice.
  - **Track:** every attempt increments `attempts`. A successful send sets the
    row to `sent` and stores `sent_at`, `subject` and, when delivered through
    Resend, the Resend email ID in `provider_message_id`. It clears the error fields.
- **Retries and failures.** `EmailDeliveryJob < ActionMailer::MailDeliveryJob`
  is the concern's `delivery_job`.
  - **Transient errors** retry with `wait: :polynomially_longer, attempts: 5`.
    These are network errors (`Net::OpenTimeout`, `Net::ReadTimeout`,
    `Net::WriteTimeout`, `EOFError`, `Errno::ECONNREFUSED`,
    `Errno::ECONNRESET`, `Errno::ETIMEDOUT`, `Errno::EHOSTUNREACH`,
    `Errno::ENETUNREACH`, `Errno::EPIPE`, `SocketError`,
    `OpenSSL::SSL::SSLError`; the owner widened the list on 2026-12-07, F-36),
    `Resend::Error::RateLimitExceededError` (429),
    `Resend::Error::InternalServerError` (500 or an unreadable reply), and
    `Resend::Error::ServerError` (other 5xx statuses such as 502 and 503, which
    resend 1.22 maps to it).
  - **During retries:** each failed attempt records `error_class` and
    `error_message` on the row, which stays `queued`.
  - **Retries exhausted:** after the fifth failed attempt the row becomes
    `failed` with `failed_at`.
  - **Permanent errors** fail at once, without retrying. These are
    `Resend::Error::InvalidRequestError` (400, 401, 422),
    `Resend::Error::NotFoundError` (404), `Resend::Error::ClientError` (other
    4xx statuses), a bare `Resend::Error` (for example a missing API key), and
    any other `StandardError` while building or sending, such as a template
    error. The first two subclass `ServerError` in resend 1.22, so their
    handlers must take precedence over the retry. The row becomes `failed`,
    and the error goes to `Rails.error.report`.
  - **Deleted row:** the job is discarded (`ActiveJob::DeserializationError`).
- **Enquiry emails (P2-16).** `EnquiryMailer#acknowledgement` and
  `#new_lead_notification`, each with HTML and text parts in the existing
  mailer layout. Content is under Data / contracts.
- **Trigger.** `Public::EnquiriesController#create` calls
  `EnquiryMailer.deliver_for(@lead)` once the lead has saved, outside any
  transaction. Rails 8.1 here has `enqueue_after_transaction_commit` false.
  - Honeypot, forged-token, too-fast, invalid and rate-limited submissions
    store no lead and send nothing, as today.
  - If enqueueing raises, the lead stays stored and the visitor still sees the
    thank-you page. The row whose job was not enqueued becomes `failed` with
    the error class, and the error is reported. The visitor must not see a
    500 and resend an enquiry that was already saved.
- **Mail bodies kept out of logs (also repairs F-18).** `ApplicationMailer`
  delivers inside an `around_deliver` that silences the mailer logger below
  info.
  - Action Mailer's debug dump of the whole encoded message goes. That dump
    would write the visitor's name, email and description from the new emails,
    and the MFA code (F-18), to development and test logs, and to production
    logs whenever the level is raised to debug.
  - Rails 8.1 subscribes the whole `deliver.action_mailer` log event at debug
    level, so its "Delivered mail …" line goes too. Production, at info, never
    printed it. The email log and the job logs record each delivery instead.
  - The parameter filter gains `recipient`, so debug-level SQL logs hide the
    address an email went to, as they already hide a lead's `email`.
- **Email delivery log, administrators only (P2-17).**
  - `GET /admin/email-deliveries` (`Admin::EmailDeliveriesController#index`)
    with `Admin::EmailDeliveryPolicy`.
  - Newest first, as one card per row like the enquiry list (design-system §7.1).
  - Each card shows:
    - the email's name ("Enquiry acknowledgement", "New enquiry notification",
      otherwise `Mailer#action`) and the recipient
    - a status badge, the queued time, the sent or failed time, and the attempts
    - for rows about a `Lead`, a "View enquiry" link
    - when present, the error class and message
  - An empty state when there are no rows.
  - An "Email log" sidebar item, shown only to administrators.
  - Status-badge mappings for the email statuses.
- **Previews.** `spec/mailers/previews/enquiry_mailer_preview.rb` for both emails.
- **Docs.**
  - `docs/integrations.md` §3 describes the implementation as built.
  - `docs/authorization.md` names `Admin::EmailDeliveryPolicy` for the email log.
  - `docs/design-system.md` lists the new badge statuses.

## Out of scope

- Resend delivery webhooks (`/webhooks/resend`) and the `delivered`, `bounced`
  and `complained` updates (optional, P8). Those statuses exist in the schema
  and the badges now, but nothing sets them yet.
- Sending domain and SPF, DKIM and DMARC (OD-03, P8). Deployment env wiring in
  `config/deploy.yml` (feature 46).
- Tracking and logging the existing mailers (password reset, staff invitation,
  MFA code). Their delivery is unchanged; only the F-18 log change touches them.
- Real sends from development (integrations §3.1 mentions an opt-in; no current
  requirement).
- Log pagination (Pagy, ADR-020, arrives with feature 18), filters, search,
  resend buttons and a detail page.
- Email status on the enquiry detail page, and any change to the thank-you
  page copy.
- A separate `mailers` queue. `config/queue.yml` already works every queue.
- Lead management and the CRM (features 17 onward).

## Build loop

- `workflow.stepReview: feature`: build every step in order without stopping,
  then present one review packet. `workflow.checkpointCommits: disabled`: no
  step commits. `/complete` makes the feature commit.
- After each step, run that step's focused specs. Run the full Verify (`bin/ci`)
  once after step 4.
- This feature adds an external service with a secret, puts personal data in
  email and touches logging, and adds an administrator-only page. So
  `qualityGates.regular.independentReview: when-sensitive` selects an
  independent review before `/complete`.
- After step 2, mark F-18 `fixed` in `blueprint/context/findings.md` with a
  resolution naming the change and its spec.
- Stop and revise the spec if a step needs a product decision this spec does
  not make.

## Build steps

- [x] 1. **Resend setup and the delivery log model.**
  - `bundle add resend`, the initializer, the production delivery method and
    the two production boot checks.
  - Migration `create_email_deliveries`, the `EmailDelivery` model and an
    `:email_delivery` factory.
  - Done when `bundle exec rspec spec/models/email_delivery_spec.rb` passes, covering:
    - a valid row, defaulting to `queued` with 0 attempts
    - required `mailer`, `action`, `recipient` and `status`
    - the database rejecting an unknown status and negative attempts
    - a unique `provider_message_id`, while several rows may have none
    - `error_message` cut to 1,000 characters
    - a row without a record

    Also: `bin/rails db:rollback` followed by `bin/rails db:migrate` leaves
    `db/schema.rb` unchanged.
  - Check:
    `SECRET_KEY_BASE_DUMMY=1 RAILS_ENV=production bin/rails runner 'p ActionMailer::Base.delivery_method'`
    prints `:resend`. If the production boot fails locally for an unrelated
    reason, record that and confirm the setting by reading the config instead.
- [x] 2. **Enquiry emails, tracked from enqueue to sent.**
  - The `TracksDelivery` concern covers enqueueing and send-time tracking. It
    still uses the default delivery job in this step.
  - `EnquiryMailer` with both actions, four views and the preview.
  - The controller hook (success path).
  - The `ApplicationMailer` log silencing.
  - Done when these pass: `bundle exec rspec spec/mailers/enquiry_mailer_spec.rb`,
    `spec/requests/public/enquiries_spec.rb`, `spec/mailers/mfa_mailer_spec.rb`,
    and the MFA send-code spec (the existing one, or a new
    `spec/services/mfa/send_code_spec.rb`). They cover:
    - **Valid POST /contact:** creates two `queued` rows about the lead. The
      acknowledgement goes to the lead's email and the notification to
      `ADMIN_NOTIFICATION_EMAIL`. Two mail jobs are enqueued whose arguments
      contain neither the email, the name nor the description. The redirect
      goes to the thank-you page.
    - **No send:** honeypot, forged-token, too-fast, invalid and rate-limited
      submissions create no rows and enqueue no jobs.
    - **Sent rows:** performing the jobs delivers two emails and marks both rows
      `sent`, with `sent_at`, `subject` and 1 attempt. `provider_message_id`
      stays nil under `:test` delivery.
    - **Through Resend:** the real `:resend` delivery method, with
      `POST https://api.resend.com/emails` stubbed by WebMock to answer
      `{"id": "<uuid>"}`. The row stores that ID, and the request carries
      `Idempotency-Key: email-delivery/<row id>`.
    - **Re-run:** a job re-run for a `sent` row sends nothing and changes nothing.
    - **Acknowledgement content:** recipient, subject, and in both parts the
      service and timeline labels and the "didn't send this" line. Neither part
      contains the contact name, the company or the description.
    - **Notification content:**
      - The subject is "New enquiry from <name>". A name containing
        `"\r\nBcc: x@example.test"` yields a one-line subject and no Bcc header.
      - Both parts list every field and link to the enquiry's admin URL.
      - A description containing `<a href="https://spam.test">` and
        `<script>` is escaped in the HTML part.
    - **Logging:** with a debug-level logger, delivering an enquiry email and
      running `Mfa::SendCode` still deliver the emails, but the log holds
      neither the description nor the code (F-18).
- [x] 3. **Retries and failure handling.**
  - `EmailDeliveryJob` becomes the concern's `delivery_job`.
  - Per-attempt error recording.
  - Enqueue-failure handling in `deliver_tracked_later`.
  - `docs/integrations.md` §3 updated.
  - Done when `bundle exec rspec spec/jobs/email_delivery_job_spec.rb spec/requests/public/enquiries_spec.rb`
    passes, covering (Resend replies stubbed by WebMock):
    - **500 then success:** the first attempt answers 500, then the send
      succeeds. Between attempts the row is `queued` with 1 attempt and
      `error_class` `Resend::Error::InternalServerError`. It then becomes `sent`,
      with 2 attempts and the error fields cleared.
    - **Repeated timeouts:** a timeout on every attempt leaves the row `failed`
      with 5 attempts, `failed_at` and the timeout's error class. There is no
      sixth attempt.
    - **429:** a 429 is retried.
    - **422:** fails at once: `failed` after 1 attempt, the error reported, no retry.
    - **Rendering error:** a stubbed error while rendering fails at once.
    - **Deleted row:** the job is discarded without an error.
    - **Enqueue failure:** with `deliver_later` stubbed to raise, POST /contact
      still stores the lead and redirects to the thank-you page. The row is
      `failed` with the error class, and the error is reported.
    - **Long error:** a long error message is stored cut to 1,000 characters.
- [x] 4. **Admin email delivery log.**
  - The route, `Admin::EmailDeliveryPolicy`, the controller and the index view.
  - The sidebar item and the status-badge mappings.
  - `docs/authorization.md` and `docs/design-system.md` updated.
  - Done when `bundle exec rspec spec/policies/admin/email_delivery_policy_spec.rb spec/requests/admin/email_deliveries_spec.rb spec/requests/security/route_walk_spec.rb`
    and the status-badge helper's spec pass, covering:
    - **Admin view:** an administrator sees the rows newest first, with name,
      recipient, badge, times and attempts. A lead's row links to
      `admin_enquiry_path(lead)`, and a failed row shows its error class and message.
    - **Escaping:** a recipient and an error message containing `<script>`
      render escaped.
    - **Empty state:** shown when there are no rows.
    - **Denied:** staff with every flag, `can_manage_leads` included, get 403.
      The route walk covers the new route automatically.
    - **Sidebar:** "Email log" appears for administrators only, and is current
      on this page.
    - **Badges:** every email status maps to a badge class.

    Also `bundle exec rspec spec/system/enquiry_spec.rb` passes. Extend the
    enquiry journey, or add a system spec, so that after a submission with jobs
    performed an administrator opens the email log and sees both emails `Sent`,
    and axe passes on that page.
- [x] 5. **Repair F-36 and F-37 (independent review of `2776b2e`).**
  - F-36: `EmailDeliveryJob::RETRYABLE_ERRORS` gains `Net::WriteTimeout`,
    `EOFError`, `Errno::ETIMEDOUT`, `Errno::EHOSTUNREACH`, `Errno::ENETUNREACH`
    and `Errno::EPIPE`. `docs/integrations.md` §3.2 says the same.
  - F-37: `Admin::EmailDeliveriesController` authorizes in
    `before_action { authorize [ :admin, EmailDelivery ] }`, like
    `Admin::EnquiriesController`.
  - Done when `bundle exec rspec spec/jobs/email_delivery_job_spec.rb spec/requests/admin/email_deliveries_spec.rb`
    passes, covering:
    - each added network error is retried, and the email goes out on the next attempt
    - staff are still refused the log with 403

    Both findings are then marked `fixed` with their resolution.

## Files / areas

- `Gemfile`, `Gemfile.lock` (`resend`)
- `config/environments/production.rb` (delivery method, boot checks), `config/initializers/resend.rb`,
  `config/initializers/filter_parameter_logging.rb` (`recipient`)
- `db/migrate/<timestamp>_create_email_deliveries.rb`, `db/schema.rb`
- `app/models/email_delivery.rb`, `spec/factories/email_deliveries.rb`
- `app/mailers/application_mailer.rb` (log silencing), `app/mailers/concerns/tracks_delivery.rb`,
  `app/mailers/enquiry_mailer.rb`
- `app/views/enquiry_mailer/{acknowledgement,new_lead_notification}.{html,text}.erb`
- `app/jobs/email_delivery_job.rb`
- `app/controllers/public/enquiries_controller.rb` (the `deliver_for` call)
- `app/controllers/admin/email_deliveries_controller.rb`, `app/policies/admin/email_delivery_policy.rb`,
  `app/views/admin/email_deliveries/index.html.erb`, `config/routes.rb`
- `app/views/layouts/admin.html.erb` (sidebar item and current section)
- `app/helpers/status_badge_helper.rb`
- Specs: `spec/models/email_delivery_spec.rb`, `spec/mailers/enquiry_mailer_spec.rb`,
  `spec/mailers/previews/enquiry_mailer_preview.rb`, `spec/jobs/email_delivery_job_spec.rb`,
  `spec/requests/public/enquiries_spec.rb`, `spec/requests/admin/email_deliveries_spec.rb`,
  `spec/policies/admin/email_delivery_policy_spec.rb`, the MFA send-code spec,
  `spec/system/enquiry_spec.rb`
- Docs: `docs/integrations.md` §3, `docs/authorization.md`, `docs/design-system.md`
- `blueprint/context/findings.md` (F-18 resolution)

## Data / contracts

**`email_deliveries` table** (UUID primary key, timestamps), as in
`docs/database-schema.md`:

| Column | Type | Rules |
|---|---|---|
| mailer | string, not null | for example `EnquiryMailer` |
| action | string, not null | for example `acknowledgement` |
| recipient | string, not null | the address the email went to |
| subject | string | set when sent |
| record_type, record_id | string, uuid | polymorphic business record; no foreign key |
| status | string, not null, default `queued` | check `IN ('queued','sent','delivered','bounced','complained','failed')` |
| provider_message_id | string | unique where not null (the Resend email ID) |
| attempts | integer, not null, default 0 | check `>= 0` |
| sent_at, delivered_at, failed_at | datetime | same type as the schema's other timestamps |
| error_class | string | |
| error_message | string | at most 1,000 characters, cut in the model |

Indexes: `(record_type, record_id)`, `(status, created_at)`, and the partial
unique index on `provider_message_id`.

**`EmailDelivery` model**
- `STATUSES` is the six values above, as an enum with `validate: true`.
- `belongs_to :record, polymorphic: true, optional: true`.
- Presence validations on `mailer`, `action` and `recipient`; `attempts >= 0`.
- `normalizes :error_message` cuts it to 1,000 characters.
- A `newest_first` scope.
- A display-name method: `EnquiryMailer#acknowledgement` reads "Enquiry
  acknowledgement", `EnquiryMailer#new_lead_notification` reads "New enquiry
  notification", and anything else reads `Mailer#action`.

**Row lifecycle**
- Created `queued` with 0 attempts before its job is enqueued.
- Each attempt increments `attempts`.
- Each failed attempt that will be retried records `error_class` and
  `error_message`, and the row stays `queued`.
- Success sets `sent`, `sent_at`, `subject` and `provider_message_id` (Resend
  only), and clears the error fields.
- A permanent error, exhausted retries or an enqueue failure sets `failed`,
  `failed_at`, `error_class` and `error_message`.
- `sent` and `failed` rows are never sent again.
- Error messages may name a recipient but never a secret. Resend errors do not
  echo the API key.

**Enquiry emails** (sender: the existing `MAIL_FROM` default)
- **Acknowledgement**
  - To `lead.email`. Subject: "We've received your enquiry".
  - Body: thanks for getting in touch with TechDrive; we've received your
    enquiry and will reply by email.
  - A short summary with the service (`service_label`) and timeline
    (`timeline_label`), both from fixed lists.
  - Last line: "If you didn't send this enquiry, you can ignore this email."
  - No contact name, company or description. Anyone can type any address into
    the public form, so the acknowledgement must not carry text the submitter
    wrote. Otherwise it could relay spam from TechDrive's domain.
- **New-lead notification**
  - To `ADMIN_NOTIFICATION_EMAIL`, with fallback `admin@example.test` outside
    production.
  - Subject: `"New enquiry from #{lead.contact_name.squish.truncate(80)}"`.
  - Body lists name, email (a mailto link in HTML), company ("Not given" when
    blank), country name, service, timeline, the received time
    (`l(created_at, format: :long)`, app time zone) and the description.
  - In HTML the description is escaped text with `white-space: pre-line`; in
    the text part it appears as written.
  - Ends with a link to `admin_enquiry_url(lead)`.
  - No IP address, user agent or consent metadata.
- Every value goes through `<%= %>`. No `html_safe`, `raw` or `simple_format`.

**`TracksDelivery`**
- Enqueue: `deliver_tracked_later(action, to:, record:)` returns the row.
- Send: the action builds the mail through a helper that returns without
  calling `mail` unless the row is `queued`.
- The helper sets `to:` from the row and the Resend `options: { idempotency_key: "email-delivery/#{row.id}" }` header.
- `EnquiryMailer.deliver_for(lead)` calls `deliver_tracked_later` for both actions.

**Routes**, inside the existing `namespace :admin`:
`resources :email_deliveries, path: "email-deliveries", only: :index`.

**Authorization**
- `Admin::EmailDeliveryPolicy`: `index? = user.admin?`. Its scope resolves to
  `scope.all` for an administrator and `scope.none` otherwise.
- The controller runs `before_action { authorize [ :admin, EmailDelivery ] }`
  and lists `policy_scope([ :admin, EmailDelivery ]).newest_first`.
- The "View enquiry" link reads only `record_type` and `record_id`, so the list
  loads no association and makes no query per row.

**Status badges**
- `queued`: `badge-ghost`.
- `sent`: stays `badge-info`.
- `delivered`: `badge-success`.
- `bounced`, `complained` and `failed`: `badge-error`.

**Env vars:** `RESEND_API_KEY` and `ADMIN_NOTIFICATION_EMAIL` are required in
production. `MAIL_FROM` is unchanged.

## Testing

- **Focused specs per step** as listed. Then the full `bin/ci`: setup, RuboCop,
  bundler-audit with the new gem, importmap audit, Brakeman, and RSpec
  including system specs.
- **Baseline on 2026-12-07 (main at `4ba9389`):** `bin/rubocop` found no
  offenses in 233 files. `bundle exec rspec` ran 749 examples with 0 failures.
- **External calls:** Resend is never called. WebMock blocks HTTP, and the
  `:resend` path is proven by stubbing `POST https://api.resend.com/emails`,
  with replies of `{"id": …}`, 422, 429, 500 or a timeout.
- **Jobs:** use `ActiveJob::TestHelper` (`have_enqueued_mail`,
  `perform_enqueued_jobs`).
- **Error reports:** assert them through `Rails.error`, for example
  `expect(Rails.error).to receive(:report)` or Rails' error-reporter assertions.
- **System spec:** `bundle exec rspec spec/system/enquiry_spec.rb` needs local
  Chrome and the built CSS.

## Notes for the AI

- **Recipients and job arguments:** pass only the delivery row into the mailer,
  never the lead or its fields. The row's `recipient` is the single source of
  the address.
- **Enqueue timing:** enqueue only after the lead's save has committed. Never
  inside a transaction: Solid Queue uses its own database in production.
- **NullMail:** delivery callbacks run even when the action did not call `mail`
  (`ActionMailer::Base::NullMail`). Tracking must act only when a real
  `Mail::Message` was built.
- **Handler order:** `ActionMailer::MailDeliveryJob` already has
  `rescue_from StandardError`, and handlers declared later take precedence.
  Order the subclass's handlers so the transient errors retry and the
  permanent ones fail at once.
- **Provider ID:** per its docs, the Resend gem sets `mail.message_id` to the
  Resend ID after a successful send. `:test` and `:file` deliveries also get a
  Mail-generated Message-ID, so store `provider_message_id` only when the
  delivery method is `Resend::Mailer`.
- **Idempotency header:** confirm that the gem's `options:` mail header is
  harmless under `:test` and `:file` delivery. If it isn't, add it only when
  delivering through `:resend`, and keep the WebMock spec proving
  `Idempotency-Key` reaches Resend.
- **Logger:** `Rails.logger` is an `ActiveSupport::BroadcastLogger` and responds
  to `silence`. Silence only around delivery.
- **Escaping:** enquiry text in the emails stays escaped. Subjects use
  `squish` so a crafted name cannot add header lines.
- **Boundaries:** don't touch `config/deploy.yml`, `config/queue.yml`, the
  thank-you page or the existing mailers' delivery calls.
- **Comments:** keep them sparse (coding standards, Comments). Explain why,
  for example the no-echo acknowledgement or the idempotency key.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":24530,"specSha256":"cdf2726edd3d3879693160b0dcc4eb5ed809d09a2d1db763064d5059030e52ae","branch":"refs/heads/feature/enquiry-emails-and-delivery-log","head":"3e4f64cf9bdab6f972b94fe6626714d3f6432e9f","baseRef":"refs/heads/main","baseCommit":"4ba9389a96419d6be4da85adb3c675fe05712379","sourceTree":"f3ed9b5ba1a786f0a62214ced58ce2f8472fa2b5","landing":"local-merge","absentOptional":[]} -->

## Findings

### 16b/F-18 [P2] closed - The emailed sign-in code is written to the log by the mail delivery debug dump

**File:** app/services/mfa/send_code.rb:13
**Found:** 2026-10-26 by /audit independent (scope: current; lens: security)
**Why it matters:** The spec's data contract says the code "is never stored, logged, or put in audit metadata or flash". `MfaMailer.code(...).deliver_now` fires Action Mailer's `deliver` notification. Its log subscriber prints `Delivered mail ...` at info level, then the whole encoded message at debug level, including `Your sign-in code is: NNNNNN`. After a full-suite run, `log/test.log` holds 93 such lines with real codes. Development and test log at debug. Production defaults to `RAILS_LOG_LEVEL=info`, so production logs carry the code only when someone raises the level to debug, for example while troubleshooting. Anyone who can read such a log and knows the password can finish an administrator sign-in within the 10-minute lifetime. This is P2 rather than P1 because the default production level does not expose the code.
**Suggested fix:** Deliver at no lower than info level, for example `Rails.logger.silence(Logger::INFO) { MfaMailer.code(session.user, code).deliver_now }`. This keeps the info-level `Delivered mail` line and drops only the debug body dump. Add a spec that attaches a debug-level `StringIO` logger, calls `Mfa::SendCode`, and expects the output to exclude the sent code. No current requirement is lost. Development file delivery under `tmp/mails` still holds the code by design.
**Resolution:** Fixed in feature 16b step 2. `ApplicationMailer` now delivers inside an `around_deliver` that silences the mailer logger below info (`app/mailers/application_mailer.rb`), so Action Mailer's debug dump of the encoded message is no longer written for any mailer, `MfaMailer` included. In Rails 8.1 the whole `deliver.action_mailer` log event is subscribed at debug, so its "Delivered mail" line goes too; production at info never printed it. Covered by "keeps the code out of a debug log (F-18)" in `spec/services/mfa/send_code_spec.rb` and the matching enquiry example in `spec/mailers/enquiry_mailer_spec.rb`, both with a debug-level broadcast logger. Both examples fail when the callback is removed. Re-reviewed 2026-12-07 by /audit independent (target 2776b2e): closed. `Mfa::SendCode` (`app/services/mfa/send_code.rb:13`) still delivers `MfaMailer.code(...).deliver_now`, and `MfaMailer` inherits the `around_deliver` in `app/mailers/application_mailer.rb:8`, which raises the mailer logger to info for the delivery. The installed Action Mailer 8.1 `LogSubscriber` registers `subscribe_log_level :deliver, :debug`, so the whole delivery event, body dump included, is skipped while silenced. "keeps the code out of a debug log (F-18)" passes in this pass's focused run and full suite. The repair adds no new defect: production at info never printed the dropped lines, and the silence is thread-local and limited to delivery.

### 16b/F-36 [P3] closed - Common transient socket errors fail an enquiry email at once instead of retrying

**File:** app/jobs/email_delivery_job.rb:6
**Found:** 2026-12-07 by /audit independent (scope: current; lens: quality)
**Why it matters:** `RETRYABLE_ERRORS` lists exactly the classes the spec names (`Net::OpenTimeout`, `Net::ReadTimeout`, `Errno::ECONNREFUSED`, `Errno::ECONNRESET`, `SocketError`, `OpenSSL::SSL::SSLError`, `Resend::Error::ServerError`). Every other error falls through to `rescue_from(StandardError)` and fails at once. HTTParty passes Net::HTTP's other transient failures straight through. A scratch probe spec (run outside the repo, then deleted) stubbed `POST https://api.resend.com/emails` to raise `EOFError`, `Errno::ETIMEDOUT`, `Errno::EHOSTUNREACH` and `Net::WriteTimeout`. Each left the row `failed` after 1 attempt, with no retry enqueued. A single network blip of these kinds therefore drops the visitor acknowledgement or the agency notification for good, which works against the goal of background delivery "with retries". The lead stays stored, the failed row shows in the email log and the error is reported, so nothing is lost silently. The code matches the spec; the gap is in the spec's list.
**Suggested fix:** Add `EOFError`, `Errno::ETIMEDOUT`, `Errno::EHOSTUNREACH`, `Errno::ENETUNREACH`, `Errno::EPIPE` and `Net::WriteTimeout` to `RETRYABLE_ERRORS`. Alternatively, use `Timeout::Error` in place of the two `Net::*Timeout` classes, which also covers `Net::WriteTimeout`. Update the spec's transient list and `docs/integrations.md` §3.2, and add one of the new classes to the job spec. The idempotency key already makes these retries safe. This changes the spec's error classification, so it needs the owner's decision. No current requirement is lost.
**Resolution:** Fixed in feature 16b step 5 (owner decision 2026-12-07 to widen the retry list). `EmailDeliveryJob::RETRYABLE_ERRORS` (`app/jobs/email_delivery_job.rb:6`) now also lists `Net::WriteTimeout`, `EOFError`, `Errno::ETIMEDOUT`, `Errno::EHOSTUNREACH`, `Errno::ENETUNREACH` and `Errno::EPIPE`; the spec's transient list and `docs/integrations.md` §3.2 say the same. Covered by "retries <error> and sends the email on the next attempt" in `spec/jobs/email_delivery_job_spec.rb`, one example per added class: the first attempt leaves the row `queued` with the error class, the second sends it. All six examples fail against the previous list. Re-reviewed 2026-12-07 by /audit independent (target 3e4f64c): closed. `RETRYABLE_ERRORS` (`app/jobs/email_delivery_job.rb:6-8`) now holds the six added classes. HTTParty raises them unwrapped from Net::HTTP, so they reach the `retry_on`. The handlers declared after it still win: `rescue_from(Resend::Error::InvalidRequestError, Resend::Error::NotFoundError)` and `discard_on ActiveJob::DeserializationError`. With the old list each class fell through to `rescue_from(StandardError)` and failed the row after one attempt, so the six "retries <error> and sends the email on the next attempt" examples guard the repair. They pass in this pass's focused run (167 examples) and full suite (809 examples). The repair adds no new defect: a scratch probe spec (outside the repo, deleted) timed out the first Resend request and captured the retry, which sent the same `Idempotency-Key: email-delivery/<row id>` and the same JSON body. The gem drops Mail's generated `Message-ID` and `Date` from the payload, so Resend's deduplication still covers a retried send.

### 16b/F-37 [P3] closed - The email log authorizes inside `index` instead of the spec's `before_action`

**File:** app/controllers/admin/email_deliveries_controller.rb:5
**Found:** 2026-12-07 by /audit independent (scope: current; lens: quality)
**Why it matters:** The spec's Authorization contract says the controller runs `before_action { authorize [ :admin, EmailDelivery ] }`. That is also the local pattern in `Admin::EnquiriesController`, whose comment gives the reason: authorization runs before any lookup, so refused staff always get 403, never 404. The new controller instead calls `authorize` as the first line of `index`. Behaviour is identical today: `index` is the only action, `verify_authorized` would catch a missing call, and the request spec's 403 example passes. The drift matters once the planned `show` action arrives (`docs/project-plan.md:285` lists `only: %i[index show]`). Copying this controller invites a lookup before authorization, which answers 404 instead of 403 for refused staff.
**Suggested fix:** Replace the in-action call with `before_action { authorize [ :admin, EmailDelivery ] }` above `index`, as the spec and `Admin::EnquiriesController` do. No current requirement is lost.
**Resolution:** Fixed in feature 16b step 5. `Admin::EmailDeliveriesController` now authorizes in `before_action { authorize [ :admin, EmailDelivery ] }` (`app/controllers/admin/email_deliveries_controller.rb:5`), as the spec and `Admin::EnquiriesController` do. The 403 example for staff with every flag in `spec/requests/admin/email_deliveries_spec.rb` and the route walk still pass. Re-reviewed 2026-12-07 by /audit independent (target 3e4f64c): closed. `app/controllers/admin/email_deliveries_controller.rb:5` runs `before_action { authorize [ :admin, EmailDelivery ] }`, the same shape and comment as `app/controllers/admin/enquiries_controller.rb:5`. `index` then only lists `policy_scope([ :admin, EmailDelivery ]).newest_first`, so `Admin::BaseController`'s `verify_authorized` and `verify_policy_scoped` are both satisfied. In this pass's runs, the 403 example for staff with every flag and the route walk pass (signed-out visitors are redirected, client users get 403). The repair adds no new defect.

## Independent review

**Status:** passed
**Target commit:** 3e4f64cf9bdab6f972b94fe6626714d3f6432e9f
**Base commit:** 4ba9389a96419d6be4da85adb3c675fe05712379
**Base ref:** main
**Spec hash:** cdf2726edd3d3879693160b0dcc4eb5ed809d09a2d1db763064d5059030e52ae
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-07T07:07:46Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-07T07:22:06Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git ls-files --stage`, `git status --porcelain --untracked-files=all`: pass (HEAD equals target; merge base equals base, and local `main` sits at the base; the spec hash matches; the spec is tracked with no snapshot; only `blueprint/context/review.md` differed before this pass)
- `bin/rubocop`: pass (248 files, no offenses)
- `bundle exec brakeman --no-pager --quiet --exit-on-warn --exit-on-error`: pass (0 warnings, 0 errors). Run directly because `bin/brakeman` adds the network-backed `--ensure-latest`.
- `bin/bundler-audit check`: pass (no vulnerabilities against the local advisory database dated 2026-12-03, not updated)
- `bin/importmap audit`: unavailable (network-backed; not run)
- `bundle exec rspec` on the email delivery model, enquiry mailer, MFA mailer, MFA send-code, email delivery job, public enquiries request, email delivery policy, admin email log request, route walk, status badge helper and admin dashboard specs: pass (167 examples, 0 failures)
- `bundle exec rspec` (full suite): pass (809 examples, 0 failures, system specs included)
- `bundle exec rspec spec/system/enquiry_spec.rb`: pass (2 examples; the extended journey performs the jobs, opens the email log as an administrator, sees both emails `Sent` and passes axe)
- `SECRET_KEY_BASE_DUMMY=1 RAILS_ENV=production bin/rails runner` printing the delivery method, whether `Resend.api_key` is nil, `raise_delivery_errors`, `perform_deliveries` and `ActiveSupport::Logger.silencer`: pass (`:resend`, no key outside a real deploy, `true`, `true`, `true`)
- `RAILS_ENV=production bin/rails runner 'p 1'` once without `RESEND_API_KEY` and once without `ADMIN_NOTIFICATION_EMAIL` (other variables set to placeholders): pass (each refuses to boot with its spec-style message)
- `bundle exec rspec <scratch retry-payload probe>` (outside the repo, deleted): pass (a timed-out first send and its retry carried the same `Idempotency-Key` and the same JSON body; a 409 reply then fails the row at once as `Resend::Error::ClientError`)
- `bin/rails db:rollback` then `bin/rails db:migrate`: unavailable (the reviewer may not run migrations or rollbacks)
- `bin/ci`: unavailable as a whole (runs `bin/setup` and the network-backed importmap audit); its other steps were run individually above

## Evidence

- Spec coverage, checked item by item against `blueprint/context/current-feature.md`: Resend setup and boot guards (`config/environments/production.rb:15-22,84-85`, `config/initializers/resend.rb`), the table, constraints and indexes (`db/migrate/20261207063738_create_email_deliveries.rb`, `db/schema.rb`), the model contract (`app/models/email_delivery.rb`), the enqueue, send and track contract (`app/mailers/concerns/tracks_delivery.rb`), retry and failure handling (`app/jobs/email_delivery_job.rb`), both emails and their content rules (`app/mailers/enquiry_mailer.rb`, four views), the trigger after save (`app/controllers/public/enquiries_controller.rb:33`), log silencing and the `recipient` filter (`app/mailers/application_mailer.rb`, `config/initializers/filter_parameter_logging.rb`), and the admin email log with its policy, route, sidebar item, badges, previews and docs.
- Handler precedence in the installed gems: `ActionMailer::MailDeliveryJob` (actionmailer 8.1.4.1) declares `rescue_from StandardError`. The subclass's later handlers win in reverse order: `discard_on DeserializationError`, then `InvalidRequestError`/`NotFoundError` (both subclass `ServerError` in resend 1.22.0), then the retry list, then the subclass's `StandardError`. The installed `Resend::Error.for_status` maps 401, 400 and 422 to `InvalidRequestError`, 404 to `NotFoundError`, 429 to `RateLimitExceededError < ServerError` and 500 to `InternalServerError`. Other 4xx statuses map to `ClientError` and other 5xx to `ServerError`, so the spec's classification holds.
- Enqueue failure: in solid_queue 1.7.0, `SolidQueue::Job::EnqueueError` subclasses `StandardError`, not `ActiveJob::EnqueueError`, so activejob 8.1.4.1's `_raw_enqueue` does not swallow it and it reaches the concern's `rescue`. A `false` return from `deliver_later` is turned into `ActiveJob::EnqueueError`. The request specs cover both paths, and in each the visitor still reaches the thank-you page.
- Personal data: job arguments hold only the row's Global ID (asserted in `spec/mailers/enquiry_mailer_spec.rb`). The acknowledgement echoes only `service_label` (a published service name or "Not sure yet", `app/models/lead.rb:64-72`) and `timeline_label` (a fixed list). The notification escapes every value and uses no `html_safe`, `raw` or `simple_format`. A `squish`ed subject defeats header injection. The admin log escapes the recipient and error text (request spec).
- Logging: Action Mailer 8.1's `LogSubscriber` registers `subscribe_log_level :deliver, :debug`, so the `around_deliver` silence at info drops the encoded-message dump for every mailer. The debug-logger examples for the enquiry emails and `Mfa::SendCode` pass. Production keeps `raise_delivery_errors` true, so Resend errors reach `track_delivery` and the job handlers and are never recorded as `sent`.
- Authorization: `Admin::BaseController` requires staff and runs `verify_authorized` and `verify_policy_scoped`. `Admin::EmailDeliveryPolicy` admits `user.admin?` only (deactivation-aware), and its scope is empty for everyone else. The route walk covers `/admin/email-deliveries` for signed-out visitors and client users.
- Performance: the log view reads only columns (`record_type` and `record_id` for the link) and loads no association, so it makes no per-row query. The enquiry POST adds two inserts and two enqueues. Pagination is deferred to feature 18 by the spec.
- Tests lens: no focused, skipped or pending examples in the delta's specs. Time-dependent examples use `travel_to` or `freeze_time`. External HTTP is WebMock-stubbed. Every spec done-when for steps 1 to 5 has a matching example.
- Ledger: F-36 and F-37 re-examined against the repaired code and closed. F-18 (closed by the previous pass) is unaffected: `app/mailers/application_mailer.rb` did not change in `2776b2e..3e4f64c` and its examples pass. The other open entries (F-19 to F-35) concern files outside this delta and were not changed.

## Findings

- F-36 [P3]: fixed -> closed (re-reviewed at `app/jobs/email_delivery_job.rb:6-8`)
- F-37 [P3]: fixed -> closed (re-reviewed at `app/controllers/admin/email_deliveries_controller.rb:5`)
- No new findings in this pass

## Remaining risk

- `bin/importmap audit` was unavailable (network-backed). This delta changes no JavaScript or importmap pins.
- `bin/bundler-audit` used the local advisory database dated 2026-12-03 without updating it. The new gems `resend` 1.22.0, `httparty` 0.25.1, `multi_xml` 0.9.1 and `csv` 3.3.7 were checked only against that copy.
- The `bin/brakeman` latest-version check (`--ensure-latest`) was skipped because it needs the network.
- The migration rollback round-trip (`bin/rails db:rollback` then `bin/rails db:migrate`) was not run, because the reviewer may not change the database. `db/schema.rb` was compared with the migration by reading.
- Resend itself was never called. Its idempotency, error replies and returned email ID are proven only against the installed gem and WebMock stubs, so a 409 for an idempotent request still in flight would fail the row as `Resend::Error::ClientError`.
- The email log lists every row with no limit until pagination arrives with feature 18 (out of scope by the spec).
- The acknowledgement goes to any address typed into the form. Its content is fixed and the per-IP rate limit applies, but sending to strangers' addresses from many IPs could still hurt sender reputation. The PRD requires this behaviour.
- Correct failure tracking relies on production's default `raise_delivery_errors = true`. `config/environments/production.rb:79` keeps the generator's commented `false` line, and no spec pins the production value.
- Check was not required and was not run. Browser evidence is limited to `spec/system/enquiry_spec.rb` with axe.

## Try it now

Run or do:

Run `bin/dev`, then open http://localhost:3000/rails/mailers/enquiry_mailer/acknowledgement and http://localhost:3000/rails/mailers/enquiry_mailer/new_lead_notification.

Expected:

The acknowledgement has the subject "We've received your enquiry", is addressed to jordan@example.test, lists Service "Business websites" and Timeline "In 1 to 3 months", and ends with the "If you didn't send this enquiry" line. It shows no name, company or description. The notification has the subject "New enquiry from Jordan Lee", is addressed to admin@example.test, lists the enquiry's fields and has an "Open the enquiry" link. Both previews offer HTML and text versions.

This proves:

Both enquiry emails render with the agreed content, and the acknowledgement repeats nothing the visitor typed.
