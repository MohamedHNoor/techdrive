# Deployment and Operations

Deployment options and operational requirements for Nodeva Digital. Hosting
is open (OD-01); this document compares options and lists what any choice
must provide. Source: PRD §21, §22, §24 Phase 8, §25.24.

## 1. Runtime shape

| Component | Need |
|---|---|
| Web | Puma behind Thruster (already in the Dockerfile), HTTPS, WebSockets for Action Cable |
| Jobs | Solid Queue: inside Puma (`SOLID_QUEUE_IN_PUMA=true`) for a single small server, or a separate `bin/jobs` process |
| Database | PostgreSQL (major version 16 or newer recommended), four logical databases from `config/database.yml`: primary, cache, queue, cable. They can live on one server. |
| Storage | S3-compatible object storage, one private and one public bucket (OD-04) |
| Email | Resend with a verified domain (OD-03) |
| Payments | Stripe account with a webhook endpoint at `https://APP_HOST/webhooks/stripe` |
| DNS | Domain (OD-02), SPF, DKIM, DMARC records |

Expected load (A-01) is small: one web server with 2 GB RAM is enough to
start.

## 2. Hosting options

| | A. Kamal on a VPS (repo default) | B. Render | C. Fly.io / Heroku-style PaaS |
|---|---|---|---|
| Setup in repo | `config/deploy.yml`, `.kamal/secrets`, Dockerfile already present | Add `render.yaml`; Dockerfile reused | Platform config file; Dockerfile reused |
| Region near NZ | Sydney (DigitalOcean, Vultr, AWS Lightsail, Linode) | Singapore is the closest region | Sydney available on Fly.io |
| Database | Managed Postgres from the same provider (recommended) or a Kamal accessory (not recommended: backups become our job) | Managed Postgres with point-in-time recovery on paid plans | Managed or semi-managed Postgres |
| WebSockets | Yes (Kamal proxy) | Yes | Yes |
| Background jobs | Same container (in Puma) or a second Kamal role | Background worker service | Separate process group |
| TLS | Kamal proxy with Let's Encrypt | Automatic | Automatic |
| Ops burden | Highest: OS patching, firewall, monitoring | Lowest | Low |
| Cost at this scale | Lowest | Moderate | Low to moderate |

Recommendation (ADR-025, proposed): **Kamal on a Sydney-region VPS with a
managed PostgreSQL from the same provider**, because the repository is
already configured for Kamal, latency to NZ users is lowest, and a managed
database keeps backups and point-in-time recovery off our plate. Render is
the simpler alternative if nobody wants to own a server; the Blueprint
`/release` command can prepare Render configuration.

Data residency: hosting in Australia is a common choice for NZ businesses.
The privacy policy (OD-12) must disclose where data is stored; the agent does
not draft legal text.

## 3. Environments

| Environment | Purpose | Stripe | Email | Storage |
|---|---|---|---|---|
| development | local work | test keys, `stripe listen` | file delivery and previews | Disk |
| test | automated tests | stubbed | `:test` | Disk (tmp) |
| staging (recommended from P5) | client portal and billing rehearsal | test keys, Dashboard webhook | Resend with a staging subdomain, restricted recipients | separate buckets |
| production | live | live keys | Resend, verified domain | production buckets |

Staging uses fake data only, never production copies with real client data.

## 4. Configuration and secrets

- Secrets are environment variables listed in `integrations.md` §1, stored in
  the host's secret store (Kamal: `.kamal/secrets` reading from a password
  manager or env, never committed values).
- `config/master.key` stays out of Git (already ignored) and is supplied as
  `RAILS_MASTER_KEY`.
- Production settings to change from the generated defaults:
  - `config.assume_ssl = true`, `config.force_ssl = true`.
  - `config.ssl_options` and `config.host_authorization` exclude `/up`, so
    the plain-HTTP health check keeps working.
  - `config.action_mailer.default_url_options = { host: app_host, protocol: "https" }`.
  - `config.active_storage.service` from env (private service).
  - `config.hosts = [ app_host ].compact` (host header protection), where
    `app_host = ENV["APP_HOST"].presence`. Production refuses to boot without
    `APP_HOST`, except during the Docker asset build
    (`SECRET_KEY_BASE_DUMMY=1`). Done in feature 2.
  - Content Security Policy enforced with script nonces
    (`config/initializers/content_security_policy.rb`, ADR-028).
  - `config.active_record.dump_schema_after_migration` stays false.
- Boot-time checks: required env vars present; Stripe key mode matches the
  environment.

## 5. Deployment pipeline

1. Pull request: GitHub Actions runs lint, security scans and tests
   (`testing-strategy.md` §6).
2. Merge to `main`: CI runs again.
3. Deploy (manual approval in v1): `bin/kamal deploy` (or the platform's
   deploy). Kamal runs `bin/docker-entrypoint`, which already runs
   `db:prepare` before the server starts.
4. Post-deploy smoke check: `/up` returns 200, sign-in page renders, a test
   webhook from Stripe CLI to staging succeeds.
5. Rollback: `bin/kamal rollback <version>` for code. Migrations must be
   backward compatible for one release (add columns before using them, remove
   later) so a code rollback never needs a database rollback.

Automatic deploys on merge can be added once staging exists.

## 6. Backups and recovery

| Item | Requirement | Decision |
|---|---|---|
| Database | Daily automated backups plus point-in-time recovery | Retention open (OD-08); proposal: 7 days PITR, 30 daily snapshots, 12 monthly |
| Object storage | Versioning on the private bucket; lifecycle rule for old versions | Retention open (OD-08) |
| Off-site copy | Weekly logical dump (`pg_dump`) encrypted to a second provider or region | Proposal |
| Restore drill | Before launch (P8) and then quarterly: restore into a scratch database, boot the app against it, verify record counts and a sample invoice PDF | Required (PRD §21) |
| Runbook | `docs/runbooks/restore.md` written in P8 with exact commands for the chosen provider | P8 |

Recovery objectives (proposal, confirm with OD-08): RPO 24 hours worst case
(minutes with PITR), RTO 4 hours.

## 7. Monitoring

| Signal | Tool | Phase |
|---|---|---|
| Uptime | External HTTP check on `/up` and the home page, alerting the agency | P8 |
| Errors | Error tracker subscribed to `Rails.error` (OD-15) | P8 |
| Logs | JSON logs to stdout, collected by the host; `request_id` tagging (already configured) | P8 |
| Jobs | Mission Control Jobs at `/admin/jobs` (admin only); alert when failed jobs exist for more than 1 hour | P8 |
| Webhooks | Admin list of `stripe_webhook_events` with failed count on the dashboard; Stripe Dashboard webhook failure emails enabled | P6 |
| Email | Admin list of `email_deliveries` with failure count; optional Resend webhooks | P2 / P8 |
| Reconciliation | Daily Stripe reconciliation report (`integrations.md` §2.6) | P6 |
| Database | Provider metrics: connections, storage, slow queries | P8 |
| Certificates and domains | Expiry alerts (Let's Encrypt renews automatically through Kamal proxy) | P8 |

## 8. Security operations

- Dependabot is already configured (`.github/dependabot.yml`); review weekly.
- Brakeman and bundler-audit in CI block merges on findings.
- Server hardening (Kamal option): SSH keys only, firewall allowing 22 (from
  known IPs), 80, 443; unattended security upgrades.
- Database not publicly reachable; TLS required for connections.
- Least-privilege API keys: Stripe restricted key for the app if practical
  (Checkout Sessions write, PaymentIntents/Refunds read), Resend sending-only
  key, storage keys limited to the two buckets.
- Admin MFA enforced (ADR-010, emailed codes). Administrator mailboxes must have their own strong MFA, because this factor is only as strong as the mailbox.
- Annual review of staff accounts and permissions; deactivate leavers the
  same day.

## 9. Launch checklist (P8)

- [ ] OD-01 hosting, OD-02 domain, OD-03 email domain, OD-04 storage chosen.
- [ ] OD-07 tax treatment confirmed by an accountant and configured.
- [ ] OD-12 privacy policy and terms supplied and published.
- [ ] OD-13 real portfolio, testimonials (with permission) and hero image published, or sections hidden.
- [ ] OD-14 agency legal details and bank instructions entered.
- [ ] Stripe account activated, live webhook endpoint created, test payment
      in live mode with a small amount refunded.
- [ ] Resend domain verified (administrators cannot sign in without it, ADR-010); SPF, DKIM, DMARC records live; test emails
      received in Gmail and Outlook without spam warnings.
- [ ] Backups verified with a restore drill (§6).
- [ ] Monitoring and alerts firing to a real inbox.
- [ ] Security review and accessibility review completed (P8 tasks).
- [ ] First administrator created and able to receive MFA codes by email; seeds contain no secrets.
- [ ] Production documentation (`docs/runbooks/`) complete.

## 10. Staged launch option (OD-11, not chosen)

OD-11 was resolved as an all-at-once launch after P8. For reference: if the public site had launched after Phase 2, deployment work moves earlier:
hosting, domain, email domain, public storage bucket and monitoring basics are
needed in P2, while the client portal and billing stay behind feature
switches (routes not mounted) until their phases complete. The tasks for this
are listed as optional `P2-L*` tasks in `project-plan.md`.
