# Fix: Pin the request logger's log tags

**Type:** Fix
**Status:** verified
**Branch:** fix/pin-the-request-logger-s-log-tags
**Fixes:** F-16

## The problem

`config/initializers/token_path_log_filter.rb` swaps `Rails::Rack::Logger` for `TokenPathFilteringLogger`, passing `Rails.application.config.log_tags` as the taggers. In production that keeps the `[request_id]` tag on every log line.

`spec/config/token_path_log_filter_spec.rb` only checks that the class is in the middleware stack. If a later edit dropped or changed the third argument to `swap`, every spec would still pass, and production logs would silently lose their request ids.

## The fix

Add one expectation to the middleware example: the `TokenPathFilteringLogger` entry's `args` equal `[ Rails.application.config.log_tags ]`.

This is a spec-only change; no app code changes. Dropping the argument then fails the spec, because the args would be `[]` rather than `[ log_tags ]`.

## Build steps

- [x] **1. Pin the logger's arguments.**
  - Extend the "is the request logger in the middleware stack" example in `spec/config/token_path_log_filter_spec.rb`.
  - **Done when** the spec passes, and fails when the `Rails.application.config.log_tags` argument is removed from the `swap` call in the initializer (mutation check). The full suite, RuboCop and Brakeman stay green.

## Verify

- `bundle exec rspec spec/config/token_path_log_filter_spec.rb` passes.
- Temporarily delete `, Rails.application.config.log_tags` from the initializer and rerun: the example fails. Restore the line.
- Full gate: `bundle exec rspec`, `bin/rubocop`, `bin/brakeman --no-pager`.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":1634,"specSha256":"3bfbc1cd637e9d01c2b7e64220d16a8777a31034ec94947b501ab4a753861d1d","branch":"refs/heads/fix/pin-the-request-logger-s-log-tags","head":"e68d65ed9ac48696dc28dbfdfff6389b6e2671d4","baseRef":"refs/heads/main","baseCommit":"e68d65ed9ac48696dc28dbfdfff6389b6e2671d4","sourceTree":"1d967b116dcd603a2f9e95dee6efd0dea32a7ebb","landing":"local-merge","absentOptional":[]} -->
