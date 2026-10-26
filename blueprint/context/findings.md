# Findings

> **Generated file.** The findings ledger: review findings raised by `/audit`
> against the work in progress, each with a durable ID, severity (P0-P3), and
> status. `/implement` marks repaired findings `fixed`, a later `/audit` pass
> moves them to `closed`, and `/complete` refuses to land while any P0 or P1
> finding is `open` or `fixed`, then archives resolved findings with the work
> and resets this file.

### F-16 [P3] fixed - No spec pins the request logger to the configured log tags

**File:** config/initializers/token_path_log_filter.rb:12, spec/config/token_path_log_filter_spec.rb:9
**Found:** 2026-10-26 by /audit independent (scope: current; lens: tests)
**Why it matters:** The swap passes `Rails.application.config.log_tags` as the logger's taggers, and today
that is right: in production the middleware gets `[[:request_id]]`, the same arguments as Rails' default
`middleware.use ::Rails::Rack::Logger, config.log_tags`. A production-env runner confirmed this, and a tagged
logger printed `[rid-1] Started GET "/invitations/[FILTERED]..."`. But the spec builds the logger with `[]` and
only checks the class in the stack. If the third argument were dropped or changed, every spec would still
pass, and production logs would silently lose their `request_id` tags. The test env sets no log tags, so
nothing else would notice.
**Suggested fix:** In the middleware example, add
`expect(Rails.application.middleware.find { it.klass == described_class }.args).to eq([ Rails.application.config.log_tags ])`.
No current requirement is lost.
**Resolution:** Fixed by fix/pin-the-request-logger-s-log-tags: `spec/config/token_path_log_filter_spec.rb` now expects the `TokenPathFilteringLogger` middleware args to equal `[ Rails.application.config.log_tags ]`. Removing the argument from the swap makes it fail (expected `[nil]`, got `[]` in test). Awaiting re-review.
