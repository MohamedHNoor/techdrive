# TechDrive

**Digital products. Built to perform.**

TechDrive is a web development and software agency working with clients in New
Zealand and around the world. This repository holds the software that runs the
agency: the public website at [techdrive.dev](https://techdrive.dev), the tools
the team uses to win and deliver work, and a private portal where clients
follow their projects.

![The TechDrive home page: the headline "Software built to keep you moving.", buttons to start a project or see how the agency works, and an example of the client portal showing five projects and their progress](docs/images/home-page.png)

## Why one system?

Running an agency usually means juggling many separate products: a website, a
sales tracker, proposal documents, project tools, long email threads, invoices
and payment records. Details get copied by hand from one to the next, and
nobody has a single view of the business.

TechDrive puts the whole journey in one place:

1. A visitor finds the website and asks about a project.
2. The enquiry becomes a **lead** that the team follows up.
3. The team sends a **proposal**, and the client accepts it online.
4. The client and their **project** are set up automatically.
5. The team works through the project's stages, and the client watches
   progress, sends messages and approves finished work.
6. TechDrive sends an **invoice**, the client pays by card or bank transfer,
   and a **receipt** goes out by itself.

## Who uses it

| Who | What they do |
|---|---|
| **Website visitors** | Read about TechDrive's services and get in touch about a project. |
| **Administrators** | Run the agency: the team, clients, sales, projects, billing and settings. |
| **Staff** | Do the work. They see only the projects and leads assigned to them, plus any extra areas an administrator switches on, such as finances. |
| **Clients** | Sign in to a private portal to follow their projects, approve work, share files and pay invoices. |

Nobody can sign themselves up. Every team member and client account starts
with an invitation from TechDrive.

## What works today

The foundations and most of the public website are built:

- **The website:** the home page shown above, a sitemap so search engines can
  find every page, and terms, privacy and cookie pages, linked from the
  footer, that say "being written" until their wording is final. "Start a
  project" opens a contact form with a searchable country list. Each enquiry
  is saved, spam is filtered out without a CAPTCHA, and the team reads
  enquiries in the admin area. "Book a call" opens an email to
  info@techdrive.dev.
- **Secure sign-in:**
  - Accounts are by invitation only, and forgotten passwords are reset by
    email.
  - Administrators also enter a 6-digit code, emailed to them each time they
    sign in.
  - Sessions end after a period of inactivity, and after 30 days at most.
    Anyone can see where they are signed in and sign out other devices.
- **Team management:** administrators invite staff, set each person's role and
  permissions, and can deactivate or bring back an account.
- **Agency settings:** administrators edit the agency's name, time zone,
  contact details, social links and the default search engine text.
- **Security log:** sign-ins and failed attempts, password changes,
  invitations, permission changes and settings changes are all recorded.
- **The client portal:** the private area is in place, and each client can
  reach only their own organisation. Inviting clients arrives with the sales
  stage, and their dashboard fills in as the project and billing stages are
  built.

## What's coming

The work is built in eight stages. Version 1.0 launches once all eight are
done.

| Stage | What it adds | Status |
|---|---|---|
| 1. Foundation | Sign-in, security, team roles and permissions, the look and feel | Done |
| 2. Website | Home page, sitemap, and the contact page with its enquiry form and the team's enquiry list are done. Next: automatic emails about each enquiry | In progress |
| 3. Sales | Lead tracking board, follow-up reminders, proposals with PDFs, online acceptance | Planned |
| 4. Projects | Phases, milestones, tasks, time tracking and project files | Planned |
| 5. Client portal | Project progress, messages, milestone approvals, change requests, file sharing | Planned |
| 6. Billing | Invoices for fixed-price, milestone and hourly work, card payments through Stripe, bank transfers, receipts, overdue reminders | Planned |
| 7. Reports | Finance, sales and project reports, with spreadsheet downloads | Planned |
| 8. Launch | Security, accessibility and speed reviews, live hosting, monitoring, backups and go-live | Planned |

The detailed, feature-by-feature checklist is in
[the build plan](blueprint/build-plan.md).

## The rules it follows

These promises shape how the software is built:

- **People see only what is theirs.** Staff see their own assignments, and
  clients see only their own organisation's projects and invoices.
- **Money is exact.** Amounts are stored to the cent, and New Zealand and US
  dollars are never added together. Totals are always shown per currency.
- **Sent documents don't change.** An accepted proposal or an issued invoice
  is kept exactly as it was sent. Mistakes are corrected by cancelling it or
  issuing a credit note, never by editing or deleting the original.
- **Payments are confirmed by the bank, not the browser.** A card payment
  counts only when Stripe confirms it directly, and an uploaded payment
  screenshot never marks an invoice as paid.
- **Accessible to everyone.** Pages are built to meet the WCAG 2.2 AA
  accessibility standard, so they work with a keyboard and a screen reader.

## Learn more

- [Product requirements](docs/PRD.md): everything version 1.0 must do.
- [Project plan](blueprint/project-plan.md): a shorter summary of the product
  and the decisions made so far.
- [Build plan](blueprint/build-plan.md): what has been built and what is next.
- [Design system](docs/design-system.md): colours, fonts and page components.
- [Decision log](docs/decisions.md): why things were done the way they were.

---

## For developers

TechDrive is a Ruby on Rails 8.1 application backed by PostgreSQL. It uses
Hotwire (Turbo and Stimulus), Tailwind CSS v4 with daisyUI 5, the Solid
Queue, Cache and Cable adapters, Active Storage with libvips for images,
Pundit for authorization, and RSpec with Capybara for tests.

### Requirements

- Ruby 3.4.13 (see `.ruby-version`) and Bundler
- PostgreSQL
- libvips, to resize uploaded images (the app still starts without it)
- Google Chrome, for the browser tests

### Get started

```sh
bin/setup                                  # install gems, prepare the database, start the server
bin/setup --skip-server                    # the same, without starting the server
bin/dev                                    # Rails on http://localhost:3000 plus the Tailwind watcher
bin/rails runner db/content/populate.rb    # optional: fill the website content
```

Preparing a new database also creates three development accounts:
`admin@example.test`, `staff@example.test` and `client@example.test`, each with
the password `development-only-password`. Development emails, including the
administrator sign-in code, are kept instead of being sent: read them at
http://localhost:3000/letter_opener while `bin/dev` is running.

To create the first administrator on a real server, run
`bin/rails techdrive:create_admin`.

### Everyday commands

| Task | Command |
|---|---|
| Run every check, as CI does | `bin/ci` |
| All tests | `bundle exec rspec` |
| Tests without the browser | `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"` |
| Browser tests only | `bundle exec rspec spec/system` |
| Style check | `bin/rubocop` (add `-a` to fix what it can) |
| Security scans | `bin/brakeman --no-pager`, `bin/bundler-audit`, `bin/importmap audit` |
| Build the CSS once | `bin/rails tailwindcss:build` |
| Rails console | `bin/rails console` |

The browser tests need the compiled stylesheet in `app/assets/builds/`, which
is not committed. `bin/ci` builds it for you. When you run the tests by
themselves, run `bin/rails tailwindcss:build` first.

GitHub Actions runs the same checks on every pull request and every push to
`main`: the Ruby and JavaScript security scans, the style check, and the full
test suite against PostgreSQL 19.

### Deployment

The app ships as a Docker image deployed with Kamal (`bin/kamal`, configured
in `config/deploy.yml`). The hosting provider is still to be chosen. See
[docs/deployment.md](docs/deployment.md).

### How the work is organised

Features are planned and built one at a time with the AI Blueprint workflow
described in [AGENTS.md](AGENTS.md). Each finished feature or fix is recorded
under `blueprint/history/`.
