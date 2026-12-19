# Fix: Update crass for the CSS sanitizer advisory

**Type:** Fix
**Status:** verified
**Branch:** fix/update-crass-for-the-css-sanitizer-advisory

## The problem

CI's `scan_ruby` job fails on `main` (the push of `fb077f7`, run 50442271547). `bin/bundler-audit` reports crass 1.0.9: GHSA-r354-rvfx-wqvc, "Incorrect serialization of adjacent tokens enables CSS sanitizer bypass", solution "update to '>= 1.0.10'". The advisory database CI uses was updated on 2026-12-18, so this is a new advisory against an existing dependency, not a code change. The local `bundle-audit check` now reports it too. The run's `lint`, `test` and `scan_js` jobs passed.

crass isn't in the `Gemfile`. loofah 2.25.3 requires it (`crass (~> 1.0.2)`), rails-html-sanitizer 1.7.2 uses loofah, and Action Text uses that sanitizer to clean CMS rich text (FAQ answers, service descriptions, page section bodies) when it renders (ADR-026). The project requires dependency checks (project overview, security). Until the lockfile changes, every push to `main` and every pull request fails this check.

## The fix

Update only crass in `Gemfile.lock`, to the newest 1.0.x release (1.0.10 or later), with `bundle update crass --conservative`. The `Gemfile` doesn't change, and no other gem moves: loofah's `~> 1.0.2` already allows the new version.

No ignore entry goes in `config/bundler-audit.yml`. The advisory concerns the sanitizer the app relies on, and a patched release exists.

It must not break rich-text sanitizing. `spec/models/concerns/cms_concerns_spec.rb` ("sanitizes hostile markup when rendered", which also expects `style=` stripped) and `spec/requests/public/pages_spec.rb` (FAQs and page sections rendered sanitized) stay green.

## Build steps

- [x] **1. Update crass.**
  - Run `bundle update crass --conservative` and read the lockfile diff: only crass's version line and its checksum line change. If the update would move any other gem, stop and report instead of widening it.
  - **Done when** `bin/bundler-audit` reports no vulnerabilities, `git diff --stat` shows only `Gemfile.lock`, the two sanitizing spec files pass, and `bin/ci` passes.

## Verify

- `bin/bundler-audit` prints "No vulnerabilities found". The local advisory database already lists this advisory, so it proves the fix.
- `bundle exec rspec spec/models/concerns/cms_concerns_spec.rb spec/requests/public/pages_spec.rb` passes.
- `bin/ci` passes. After landing, CI's `scan_ruby` job passes on `main`.


<!-- blueprint:completion {"schemaVersion":2,"specBytes":2468,"specSha256":"f414b3adf3a2a7cd9fe3e4f76746c4901d32ff1188344202dfaf052e90ab2558","branch":"refs/heads/fix/update-crass-for-the-css-sanitizer-advisory","head":"aa9cc17ed2ad246369d7df2c53236f1efe721b5e","baseRef":"refs/heads/main","baseCommit":"fb077f758a9dcbf6601b6932725a372afe43f5fb","sourceTree":"b254db06307e56c5039f8a704b314220a7872a39","landing":"local-merge","absentOptional":[]} -->

## Independent review

**Status:** passed
**Target commit:** aa9cc17ed2ad246369d7df2c53236f1efe721b5e
**Base commit:** fb077f758a9dcbf6601b6932725a372afe43f5fb
**Base ref:** main
**Spec hash:** f414b3adf3a2a7cd9fe3e4f76746c4901d32ff1188344202dfaf052e90ab2558
**Prepared by:** claude
**Builder model:** claude-opus-5-5
**Requested reviewer:** claude
**Requested model:** runtime default (exact model not known until reviewer starts)
**Requested execution:** automatic
**Requested at:** 2026-12-19T04:26:33Z
**Workflow:** regular
**Check required:** no
**Reviewer adapter:** claude
**Reviewer model:** claude-opus-5-5
**Reviewer context:** fresh subagent
**Actual execution:** automatic
**Reviewed at:** 2026-12-19T04:34:10Z
**Scope:** current
**Lenses:** quality, security, performance, tests
**Verdict:** passed
**Check result:** not-required

## Handoff

Review the active spec and the complete `fb077f758a9dcbf6601b6932725a372afe43f5fb..aa9cc17ed2ad246369d7df2c53236f1efe721b5e` delta in a fresh
session or isolated subagent without the builder conversation. Run all Audit lenses from scratch.
Run Check when required above. Do not edit product code, accept findings, or
reuse the existing findings as the review scope.

## Commands

- `git rev-parse HEAD`, `git merge-base main HEAD`, `shasum -a 256 blueprint/context/current-feature.md`, `git status --porcelain=v1 -uall`: pass (HEAD, merge base and spec hash match the request; only `blueprint/context/review.md` differed; the spec is tracked, so no snapshot applies)
- `bin/bundler-audit` (local advisory database at ruby-advisory-db `2e52e61`, 2026-12-18): pass ("No vulnerabilities found")
- `bin/bundler-audit check --database <fresh shallow clone of rubysec/ruby-advisory-db>` (upstream HEAD is the same `2e52e61`): pass
- `bundle-audit check` on the base commit's `Gemfile.lock` (scratch copy, same database): fail as expected, only crass 1.0.9 / GHSA-r354-rvfx-wqvc
- `bundle exec rspec spec/models/concerns/cms_concerns_spec.rb spec/requests/public/pages_spec.rb`: pass (42 examples, 0 failures)
- `bundle exec rspec`: pass (2111 examples, 0 failures, 0 pending, includes the headless Chrome system specs; test database empty before and after)
- `bin/rubocop`: pass (412 files inspected, no offenses detected)
- `bin/brakeman --no-pager -q`: pass (0 security warnings, 0 errors)
- RubyGems versions API for crass (read-only lookup): pass (1.0.10 is the newest release, published 2026-12-14, same author and licence as 1.0.9)
- Read-only `bin/rails runner` probe in the test environment (outside the repo, no DB writes) that counts Crass calls while Action Text renders hostile CSS: pass (see Evidence)
- All bundle commands ran with `BUNDLE_FROZEN=true`, so the lockfile was confirmed consistent with the `Gemfile` and nothing was rewritten

## Evidence

- Delta `fb077f7..aa9cc17` is two files: `Gemfile.lock` (4 lines: crass `1.0.9` to `1.0.10` in GEM and in CHECKSUMS) and the tracked fix spec. `Gemfile`, `BUNDLED WITH` (4.0.15), PLATFORMS and every other gem are unchanged, as the spec requires. No other file in either tree mentions crass.
- The new checksum `2265b74c...06f1` equals the sha256 RubyGems publishes for crass 1.0.10 and the locally cached `crass-1.0.10.gem`.
- The advisory's patched range is `>= 1.0.10`; loofah 2.25.3 requires `crass (~> 1.0.2)`, so 1.0.10 resolves with no other move. No ignore entry was added to `config/bundler-audit.yml`.
- Upstream 1.0.9 to 1.0.10 diff (installed gem sources): `parser.rb` gains token-fusion-aware serialization in `Parser.stringify`, `tokenizer.rb` tokenizes `u+` ranges only behind a new opt-in `:unicode_ranges` option. The public methods loofah calls (`Crass.parse_properties`, `Crass::Parser.stringify`, `Crass::Parser#parse_component_values`) keep their signatures. Pure Ruby, same file set, no new process, file or network calls.
- Reachability: the app has no direct Crass, Loofah, `sanitize`, `simple_format` or `strip_tags` use. Action Text renders with `Rails::HTML4::SafeListSanitizer`, whose allowed attributes exclude `style`, so the probe showed zero Crass calls while rendering `style`, `expression()` and SVG `fill` input (all stripped). The app's own sanitizing behaviour therefore does not depend on Crass output today; the update keeps the transitive dependency patched and the required dependency check green.
- The named sanitizing specs pass, and the rest of the suite is unchanged and green, so rich-text rendering still holds.
- Open findings in `blueprint/context/findings.md` are not in `Gemfile.lock` or the spec, so none were re-examined; the ledger is unchanged.

## Findings

- None

## Remaining risk

- `bin/ci` was not run by the reviewer: its Setup step runs `bin/setup`, which prepares the development database, outside this review's limits. Its RuboCop, gem audit, Brakeman and RSpec steps were run individually above; Setup, `db:test:prepare`, `tailwindcss:build` (the existing build output was used) and the importmap audit were not.
- `bin/importmap audit` was not run (network lookup against the npm registry, and the delta does not touch JavaScript pins); the spec reports CI's `scan_js` job passed on `fb077f7`.
- CI's `scan_ruby` job on GitHub was not observed; it can only pass after this lands. The spec's after-landing check remains open.
- The named sanitizing specs never reach Crass (the `style=` assertion passes because `style` is not an allowed attribute), so they would not notice a Crass regression. This is only a risk if a future change allows `style` or SVG reference attributes in Action Text or adds a `sanitize` call that does.

## Try it now

Run or do:

1. From the project root, run `bin/bundler-audit`.
2. Run `grep -n "crass (" Gemfile.lock`.

Expected:

- `bin/bundler-audit` ends with "No vulnerabilities found".
- The grep shows `crass (1.0.10)` twice: the gem entry and its checksum line.

This proves:

The bundle no longer includes the crass release named in GHSA-r354-rvfx-wqvc, so the gem audit that failed `scan_ruby` passes.
