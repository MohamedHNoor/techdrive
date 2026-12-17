# Integrations

Stripe, Resend, file storage and background jobs for TechDrive.
Decisions: ADR-015 (Stripe), ADR-016 (PDF), ADR-017 (private files), ADR-018
(Resend), ADR-023 (jobs).

## 1. Environment variables

| Variable | Used by | Dev / test | Production |
|---|---|---|---|
| `APP_HOST` | URLs in emails, Stripe redirects, canonical URLs | `localhost:3000` | final domain (OD-02) |
| `MAIL_FROM` | default sender | `TechDrive <hello@example.test>` | address on the verified domain (OD-03) |
| `ADMIN_NOTIFICATION_EMAIL` | new enquiry and proposal decision notifications | any | agency inbox |
| `RESEND_API_KEY` | Resend | unset (no real sends) | set |
| `RESEND_WEBHOOK_SECRET` | delivery events (optional, P8) | unset | set if enabled |
| `STRIPE_SECRET_KEY` | Stripe API | `sk_test_...` only | `sk_live_...` |
| `STRIPE_WEBHOOK_SECRET` | webhook signature | from `stripe listen` | from the Dashboard endpoint |
| `STORAGE_*` (bucket names, region, keys, endpoint) | Active Storage | unset (Disk) | provider credentials (OD-04) |
| `RAILS_MASTER_KEY` | credentials (Active Record Encryption keys, `secret_key_base`) | local file | host secret |
| `SOLID_QUEUE_IN_PUMA` | run jobs inside Puma | optional | per deployment choice |

Initializers read these with `ENV.fetch` in production (boot fails if a
required value is missing) and tolerate absence in development and test.
A boot-time guard refuses live Stripe keys outside production and test-mode
keys in production.

## 2. Stripe (P6)

### 2.1 Scope

- Stripe Checkout in `payment` mode for one invoice at a time.
- No Stripe Customer objects, subscriptions, saved cards, Stripe Invoicing or
  Stripe Tax in v1 (PRD §12.1, §26). Invoices are the app's own documents.
- Card payment method only at launch (ADR-015).
- Gem: `stripe` (official). No Stripe.js on our pages: the client is
  redirected to Stripe-hosted Checkout, which keeps card data entirely off our
  servers and our CSP simple.

### 2.2 Creating a Checkout Session

`Billing::StripeCheckout.call(invoice:, user:)`, called from
`Client::InvoiceCheckoutsController#create`:

1. Authorize (`[:client, invoice]`, `pay?`: owner or billing contact).
2. Lock the invoice. Require status `issued`, `partially_paid` or `overdue`,
   and `outstanding_cents > 0`.
3. If `stripe_checkout_session_id` is present and not expired, retrieve it:
   if it is still `open` and its amount equals the current outstanding
   balance, redirect to it; otherwise expire it through the API.
4. Create the session:

   ```ruby
   Stripe::Checkout::Session.create(
     {
       mode: "payment",
       payment_method_types: ["card"],
       line_items: [{
         quantity: 1,
         price_data: {
           currency: invoice.currency.downcase,          # "nzd" / "usd"
           unit_amount: invoice.outstanding_cents,       # minor units
           product_data: { name: "Invoice #{invoice.number}" }
         }
       }],
       customer_email: user.email_address,
       client_reference_id: invoice.id,
       metadata: { invoice_id: invoice.id, invoice_number: invoice.number },
       payment_intent_data: { metadata: { invoice_id: invoice.id } },
       success_url: client_invoice_url(invoice, checkout: "success"),
       cancel_url: client_invoice_url(invoice, checkout: "cancelled"),
       expires_at: 1.hour.from_now.to_i
     }
   )
   ```

   No Stripe idempotency key is used here: duplicate clicks are handled by the
   invoice row lock plus the session reuse in step 3, and a fixed key would
   return an already-expired session for 24 hours after it was expired.

5. Store `stripe_checkout_session_id` and `stripe_checkout_expires_at`, write
   an audit entry, redirect (303) to `session.url`.

The success page shows "Confirming your payment" and subscribes to the
`[invoice, :status]` Turbo Stream. It never records a payment.

### 2.3 Webhook endpoint

`POST /webhooks/stripe` -> `Webhooks::StripeController#create`

1. Read the raw body (`request.raw_post`) and the `Stripe-Signature` header.
2. `Stripe::Webhook.construct_event(payload, signature, ENV["STRIPE_WEBHOOK_SECRET"])`;
   on `JSON::ParserError` or `Stripe::SignatureVerificationError` return 400
   and log a warning (no body details).
3. Reject events whose `livemode` does not match the environment.
4. `StripeWebhookEvent.insert` with `stripe_event_id` unique, using
   `insert_all(..., unique_by: :stripe_event_id)`. A duplicate returns 200
   without enqueuing again.
5. Enqueue `StripeEventJob.perform_later(event_record.id)` and return 200
   immediately. Stripe retries non-2xx responses, so slow work never runs in
   the request.

### 2.4 Events handled

| Event | Handling |
|---|---|
| `checkout.session.completed` | If `payment_status == "paid"`, record the payment. If `unpaid` (delayed methods), mark the event processed and wait for the async event. |
| `checkout.session.async_payment_succeeded` | Record the payment. |
| `checkout.session.async_payment_failed` | Notify the client and admins; no payment recorded. |
| `checkout.session.expired` | Clear `stripe_checkout_session_id` if it matches. |
| `charge.refunded` | Create or update `refunds` rows by `stripe_refund_id`, update `payments.refunded_cents` and status, recalculate the invoice, notify admins. |
| `charge.dispute.created` | Notify administrators and write an audit entry; no automatic state change. |
| anything else | Status `ignored`. |

The Dashboard webhook endpoint subscribes only to these event types.

### 2.5 Processing a payment event

`StripeEventJob` -> `Billing::StripeEventProcessor`:

1. Lock the `stripe_webhook_events` row; return if already `processed`.
2. Read `invoice_id` from metadata and load the invoice. Cross-check
   currency and that the session belongs to this invoice. A mismatch marks
   the event `failed` and alerts administrators.
3. Call `Billing::PaymentRecorder.call(method: :stripe, invoice:,
   amount_cents: session.amount_total, currency:, provider_reference:
   payment_intent_id, ...)`. The recorder:
   - locks the invoice,
   - creates the payment (unique `(method, provider_reference)`; a duplicate
     returns the existing payment),
   - allocates `min(amount, outstanding)`,
   - leaves any excess unallocated and raises a "needs attention" item,
   - recalculates `amount_paid_cents`, status and `paid_at`,
   - writes audit entries.
4. `Billing::ReceiptIssuance` creates the receipt (unique per payment).
5. Mark the event `processed`. After commit: broadcast the invoice status,
   enqueue receipt PDF and email, create notifications.
6. Exceptions mark the event `failed` with the error class and increment
   `attempts`; the job retries with exponential backoff (5 attempts), then
   stays `failed` and appears in the admin webhook list for a manual retry.

### 2.6 Reconciliation

`StripeReconciliationJob` runs daily (`config/recurring.yml`): lists
PaymentIntents and refunds from the previous 3 days through the API and
compares them with `payments` and `refunds`. Missing or mismatched records
are reported to administrators (email plus a dashboard alert). It never
creates payments on its own; an administrator replays the event from the
webhook list.

### 2.7 Local development and testing

- `stripe listen --forward-to localhost:3000/webhooks/stripe` gives a
  local `whsec_...` secret. `stripe trigger checkout.session.completed` for
  smoke tests. Test cards only.
- Automated tests never call Stripe: outgoing calls are stubbed and HTTP is
  blocked with WebMock. Webhook tests build real signed payloads with
  `Stripe::Webhook::Signature.compute_signature` so signature verification is
  exercised. See `testing-strategy.md`.

## 3. Resend email (P2 onward)

### 3.1 Setup

- Gem `resend`; `config.action_mailer.delivery_method = :resend` in
  production only; `config/initializers/resend.rb` sets `Resend.api_key` from
  `RESEND_API_KEY`. Production refuses to boot without `RESEND_API_KEY` or
  `ADMIN_NOTIFICATION_EMAIL`, like `APP_HOST` and `MAIL_FROM`.
- Development: `delivery_method = :letter_opener_web` (gem `letter_opener_web`,
  development group only), so mail is kept in `tmp/letter_opener` and read at
  `/letter_opener`, mounted only in development. Its pages may be framed by the
  app itself (`frame-ancestors 'self'`, `config/initializers/letter_opener_web.rb`)
  so the inbox can show each email; every other page keeps `'none'`. Action
  Mailer previews live in `spec/mailers/previews/`. Nothing outside production calls
  Resend; real sends from development would need an explicit opt-in env var
  and a test recipient, which no feature has needed yet.
- Test: `:test` delivery. Specs that exercise the `:resend` path stub
  `POST https://api.resend.com/emails` with WebMock.
- Logs: `ApplicationMailer` delivers with the mailer logger silenced below
  info, so Action Mailer's debug dump of each encoded message (sign-in codes,
  enquiry details) is never written. In Rails 8.1 that also drops its
  "Delivered mail" line, which production at info never printed; the delivery
  log records each send instead. `recipient` is in the parameter filter.
- DNS (P8 / OD-03): verify the sending domain in Resend; add the SPF and DKIM
  records Resend provides; publish DMARC starting at `p=none` with reporting,
  moving to `quarantine` after monitoring.

### 3.2 Delivery tracking

```ruby
class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAIL_FROM") }
  layout "mailer"
end
```

- Tracked mail uses the `TracksDelivery` concern
  (`app/mailers/concerns/tracks_delivery.rb`). `EnquiryMailer`, `CrmMailer`
  and `ProposalMailer` include it; the password reset, invitation and MFA
  emails are not tracked.
- `Mailer.deliver_tracked_later(action, to:, record:)` creates the
  `EmailDelivery` row (status `queued`) and then enqueues the mail with
  `deliver_later`, passing only the row, so job arguments and their log lines
  hold no personal data. It is called after the business record is saved,
  never inside a transaction. If the queue cannot take the job
  (`SolidQueue::Job::EnqueueError`, or `ActiveJob::EnqueueError` when
  `deliver_later` returns false), the row is marked `failed`, the error is
  reported, and the caller carries on: the stored record is never lost.
- The mailer action builds the message only while its row is `queued`, so a
  re-run job sends nothing for a `sent` or `failed` row. Each message carries
  the Resend idempotency key `email-delivery/<row id>`, so a retry after a
  timeout that Resend did accept cannot send twice.
- An `around_deliver` callback counts each attempt, records the error class
  and message of a failed attempt, and on success marks the row `sent` with
  `sent_at`, `subject` and the Resend email ID (`provider_message_id`, which
  the gem sets as the message's `message_id`; other delivery methods leave it
  empty).
- `EmailDeliveryJob` (the concern's `delivery_job`) retries network errors
  (`Net::OpenTimeout`, `Net::ReadTimeout`, `Net::WriteTimeout`, `EOFError`,
  `Errno::ECONNREFUSED`, `Errno::ECONNRESET`, `Errno::ETIMEDOUT`,
  `Errno::EHOSTUNREACH`, `Errno::ENETUNREACH`, `Errno::EPIPE`, `SocketError`,
  `OpenSSL::SSL::SSLError`), Resend's 429 and its 5xx answers (`Resend::Error::ServerError`) with
  polynomial backoff, 5 attempts in all. Resend's 400, 401, 404 and 422
  answers, other 4xx answers, a missing API key and any other error fail at
  once. A final failure marks the row `failed` with `failed_at`, the error
  class and its message (cut to 1,000 characters), and reports the error. A
  job whose row was deleted is discarded.
- Mail runs on the default queue; `config/queue.yml` works every queue.
- Administrators read the rows at `/admin/email-deliveries`
  (`Admin::EmailDeliveryPolicy`).
- Optional (P8): a Resend webhook endpoint (`/webhooks/resend`, signature
  verified) updates `delivered`, `bounced` and `complained`.

### 3.3 Templates

All 13 PRD templates (PRD §14.1) with HTML and text parts:

| Mailer | Actions | Phase |
|---|---|---|
| `PasswordsMailer` (generator) | `reset` | P1 |
| `MfaMailer` | `code` (sent with `deliver_now`, ADR-010) | P1 |
| `InvitationMailer` | `staff_invitation`, `client_invitation` | P1 (staff), P3 (client) |
| `EnquiryMailer` | `acknowledgement`, `new_lead_notification` | P2 |
| `ProposalMailer` | `issued` (to the recipient, with the stored PDF attached, feature 22a), `accepted` and `rejected` (to the agency inbox, `ADMIN_NOTIFICATION_EMAIL`, once the recipient's decision is committed, feature 22c) | P3 |
| `CrmMailer` | `follow_up_reminder` (to the follow-up's assignee, feature 20) | P3 |
| `ProjectMailer` | `update`, `new_message`, `milestone_approval_request`, `change_request_update` | P5 |
| `BillingMailer` | `invoice_issued`, `payment_reminder`, `payment_receipt`, `payment_failed` | P6 |

Rules: no passwords, tokens other than single-purpose links, or full card
details in email (PRD §14.3). Links to private documents require sign-in or
a signed expiring token; PDFs of invoices and receipts may be attached since
the recipient is the billing contact.

## 4. File storage (P2 onward)

### 4.1 Services

```yaml
# config/storage.yml (production entries depend on OD-04)
local:          { service: Disk, root: <%= Rails.root.join("storage") %> }
local_public:   { service: Disk, root: <%= Rails.root.join("storage/public") %>, public: true }
test:           { service: Disk, root: <%= Rails.root.join("tmp/storage") %> }
private_s3:     { service: S3, bucket: <%= ENV["STORAGE_PRIVATE_BUCKET"] %>, ... }
public_s3:      { service: S3, bucket: <%= ENV["STORAGE_PUBLIC_BUCKET"] %>, public: true, ... }
```

- Private attachments (project files, messages, task attachments, invoices,
  receipts, proposals, payment proofs) use the private service.
- CMS images (`media_assets`, services, portfolio, testimonials) declare
  `service: :public_*` on the attachment so they get permanent public URLs
  suitable for caching.
- Cloudflare R2, AWS S3 (`ap-southeast-2` Sydney) and other S3-compatible
  stores all work through the `aws-sdk-s3` gem. Choice is OD-04.

### 4.2 Private file access (ADR-017)

- Do not link private files with `rails_blob_path` or `url_for(attachment)`.
- `Client::ProjectFilesController#show` and the admin equivalent load the
  record through the policy scope, authorize `download?`, then
  `redirect_to file.url(expires_in: 5.minutes, disposition: :attachment)`.
- `Admin::Proposals::PdfsController` (22a) does the same for an issued
  proposal's stored PDF, with `allow_other_host: true` for cloud services.
  Controllers that build these URLs include `ActiveStorage::SetCurrent` so
  the Disk service can.
- Consider `config.active_storage.draw_routes = false` once the public CMS
  images use their own routes; at minimum, private blobs are never rendered
  with the default redirect routes. Decide in P4 task P4-11.

### 4.3 Upload validation

- Allowed types per context (images for CMS; documents, images, archives for
  project files) checked by content type detected from the file (Marcel),
  not the extension alone.
- Size limits (proposal: 25 MB per project file, 10 MB per message
  attachment, 5 MB per CMS image).
- SVG uploads only for administrators in the CMS; never served inline from
  client uploads.
- Direct uploads to the bucket use Active Storage direct upload with CORS
  restricted to `APP_HOST`.
- Malware scanning is out of scope for v1 (note as a P8 review item).

## 5. PDF generation (P3, P6)

- Prawn plus `prawn-table` (ADR-016 / OD-05, confirmed 2026-12-14).
- One class per document in `app/pdfs/` (`ProposalPdf`, `InvoicePdf`,
  `ReceiptPdf`, `CreditNotePdf`) that renders **only from the document
  snapshot**, so a re-generated PDF is identical to the issued one. A
  proposal's snapshot comes from `ProposalSnapshot.build` (21d): string keys
  and plain JSON values, so the copy stored at issue renders the same.
  Snapshot text is drawn literally; never pass `inline_format: true`.
- A draft proposal's PDF (21d) is rendered from a fresh snapshot on each
  download at `/admin/proposals/:id/pdf`, never stored, and marked "Draft
  proposal" in its heading and "Draft, not issued" on every page.
- `GenerateDocumentPdfJob` (22a) renders an issued proposal's PDF from its
  stored snapshot only and attaches it once as the private `pdf`
  (`PRO-<year>-<number>.pdf`). It writes the file before attaching it, so a
  failed write or a refused attach leaves nothing attached and the next run
  stores it again. It then queues `ProposalMailer.issued` once, unless an
  `email_deliveries` row for that proposal and action already exists. The
  email attaches the stored bytes, so it always waits for the PDF. A re-run
  finds both done and adds neither; a draft is ignored and a deleted proposal
  discarded.
- Downloads go through authorized controllers. Until the job has stored an
  issued proposal's PDF, `/admin/proposals/:id/pdf` renders it from the
  snapshot on request, under the same `PRO-<year>-<number>.pdf` name.
- Brand fonts embedded: static TTF files of Geist (Regular, Bold) and
  Bricolage Grotesque (Bold) in `vendor/fonts/`, with their SIL Open Font
  License texts. Prawn's built-in fonts cover only Windows-1252, so names with
  macrons need the embedded fonts. Tagged (PDF/UA) output is out of reach for
  Prawn; the HTML preview is the accessible version of a document.
- `prawn` 2.5 depends on `ttfunk` 1.8, which pins `bigdecimal` to 3.x.

## 6. Background jobs (Solid Queue)

### 6.1 Queues

| Queue | Jobs | Notes |
|---|---|---|
| `critical` | `StripeEventJob` | highest priority, low latency |
| `mailers` | Action Mailer delivery jobs | planned; until `critical` needs its own worker, mail runs on `default` |
| `default` | notifications, PDFs, broadcasts | |
| `low` | reconciliation, reminders, exports | |

`config/queue.yml` gives `critical` its own worker thread so payment
processing is never stuck behind email.

### 6.2 Recurring jobs (`config/recurring.yml`)

| Job | Schedule (NZ time) | Phase |
|---|---|---|
| `FollowUpReminderJob` | hourly, `low` queue (feature 20) | P3 |
| `ProposalExpiryJob` | daily 00:15 Pacific/Auckland (zone in the schedule), `low` queue (feature 22d) | P3 |
| `InvoiceOverdueJob` | daily 00:30 | P6 |
| `PaymentReminderJob` | daily 09:00 | P6 |
| `StripeReconciliationJob` | daily 03:00 | P6 |
| `SessionCleanupJob` | daily 04:00 | P1 |
| Solid Queue's own `clear_finished_jobs` | as generated | P1 |

### 6.3 Job rules

- Jobs take record IDs, not objects, and load records fresh.
- Every job is idempotent: it checks state before acting (for example
  `reminder_sent_at`, `last_reminder_offset`, `processed_at`).
- `retry_on` for transient errors (network, deadlocks), `discard_on
  ActiveJob::DeserializationError` for deleted records.
- Failures are visible to administrators (P8: Mission Control Jobs under
  `/admin/jobs`, admin only) and reported through `Rails.error`.
- Jobs enqueued inside transactions use `after_commit` hooks (or Rails 8
  `enqueue_after_transaction_commit`) so they never run before data is
  committed.
- `FollowUpReminderJob` (feature 20) sends one email per follow-up, at the
  first run at or after its due time. It claims each follow-up by setting
  `reminder_sent_at` under a row lock, after re-checking that the follow-up is
  still pending, due and on a current lead, and that its assignee can still
  open the lead. The email is queued only after the claim commits, so a crash
  in between loses that reminder rather than sending it twice. A skipped
  follow-up stays unclaimed and is checked again on the next run.

## 7. Realtime (Action Cable on Solid Cable)

- `ApplicationCable::Connection` finds the session from the signed
  `session_id` cookie and rejects the connection if missing.
- Only `Turbo::StreamsChannel` with signed stream names is used; no custom
  channels in v1.
- Broadcast after commit from services (`broadcast_append_later_to`) so
  rendering happens in jobs.
- Stream list in `architecture.md` §7.3.

## 8. Third-party dependency list (proposed)

| Gem | Purpose | Phase | Decision |
|---|---|---|---|
| `bcrypt` | `has_secure_password` (generator enables it) | P1 | ADR-009 |
| `pundit` | authorization | P1 | ADR-011 |
| `rspec-rails`, `factory_bot_rails` | test runner and test data (development and test group) | P1 | ADR-002 |
| `capybara`, `selenium-webdriver` | system specs (test group) | P1 | ADR-002 |
| `webmock` | block outbound HTTP in tests | P2 | testing |
| `resend` | email delivery | P2 | ADR-018 |
| `aws-sdk-s3` | object storage (production) | P4 or P8 | OD-04 |
| `pagy` | pagination | P3 | ADR-020 |
| `prawn`, `prawn-table` | PDFs | P3 | ADR-016 |
| `stripe` | payments | P6 | ADR-015 |
| `mission_control-jobs` | job dashboard | P8 (optional) | architecture §7.5 |
| `axe-core-capybara` (or vendored axe script) | accessibility checks in system tests | P2 | testing |

Replaced: the bare `rspec` gem becomes `rspec-rails` (ADR-002). Nothing else
is added without a recorded reason.
