# Findings

> **Generated file.** The findings ledger: review findings raised by `/audit`
> against the work in progress, each with a durable ID, severity (P0-P3), and
> status. `/implement` marks repaired findings `fixed`, a later `/audit` pass
> moves them to `closed`, and `/complete` refuses to land while any P0 or P1
> finding is `open` or `fixed`, then archives resolved findings with the work
> and resets this file.

### F-18 [P2] open - The emailed sign-in code is written to the log by the mail delivery debug dump

**File:** app/services/mfa/send_code.rb:13
**Found:** 2026-10-26 by /audit independent (scope: current; lens: security)
**Why it matters:** The spec's data contract says the code "is never stored, logged, or put in audit metadata or flash". `MfaMailer.code(...).deliver_now` fires Action Mailer's `deliver` notification. Its log subscriber prints `Delivered mail ...` at info level, then the whole encoded message at debug level, including `Your sign-in code is: NNNNNN`. After a full-suite run, `log/test.log` holds 93 such lines with real codes. Development and test log at debug. Production defaults to `RAILS_LOG_LEVEL=info`, so production logs carry the code only when someone raises the level to debug, for example while troubleshooting. Anyone who can read such a log and knows the password can finish an administrator sign-in within the 10-minute lifetime. This is P2 rather than P1 because the default production level does not expose the code.
**Suggested fix:** Deliver at no lower than info level, for example `Rails.logger.silence(Logger::INFO) { MfaMailer.code(session.user, code).deliver_now }`. This keeps the info-level `Delivered mail` line and drops only the debug body dump. Add a spec that attaches a debug-level `StringIO` logger, calls `Mfa::SendCode`, and expects the output to exclude the sent code. No current requirement is lost. Development file delivery under `tmp/mails` still holds the code by design.
**Resolution:**

### F-19 [P3] open - The challenge says a code was emailed when none was sent for this session

**File:** app/views/mfa/challenges/show.html.erb:12, app/controllers/concerns/authentication.rb:39
**Found:** 2026-10-26 by /audit independent (scope: current; lens: quality)
**Why it matters:** The gate redirects any pending administrator session to the challenge, but only `SessionsController#create` sends a code. Two reachable sessions become pending without one. The first is every administrator session that already exists when this ships, since `mfa_verified_at` is nil and there is no migration. The second is a staff session whose user is promoted to administrator. In both cases the page says "We emailed a 6-digit code to ...", but no email exists. Any entry returns "That code has expired. Send a new code." The admin can recover with "Send a new code" (`mfa_code_sent_at` is nil, so the 1-minute check passes), but the first message is wrong, and they may wait for an email that never comes.
**Suggested fix:** In the view, show the "We emailed..." hint only when `Current.session.mfa_code_sent_at` is present. Otherwise show "Send a code to your email address to continue." Add a request spec for a pending session with no code. No current requirement is lost.
**Resolution:**
