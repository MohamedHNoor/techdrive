# Design: TechDrive

The locked system for the whole product: public site (layouts/public) and app (admin, portal, sign-in). Every design run reads this first and pages share it. Change it on purpose; the file is the rule. Reference: the V2 page of the "TechDrive modern app design" canvas.

## System
- Genre: modern, product-led
- Theme: Volt (V2, 2026-12-05)
- Axes: dark chrome on light content (public and portal), dark (admin, sign-in) · grotesk display over a neutral sans · posture: confident
- Shape of the first page: a fixed home page (`public/pages/home`, copy in the template, not the CMS) drawn from the V2 Home artboard: an ink hero on a faint grid with the pill, headline, line, actions and checks on the left and the example live-projects panel on the right; the "How we work" route; the services bento; the client-portal band with a phone; the volt close. The header links to those sections (`/#how`, `/#services`, `/#portal`, `/#contact`) and "Start a project" and "Book a call" email the agency; service cards are text, not links. The only other public pages are privacy and terms, which open on an ink title band and render their CMS sections
- Signature: the route, four stops on a line filled to the current one. It draws `process_steps` (numbered stops, the last in volt) and the small tracks in the live-projects panel and phone (`HomepageHelper#route_track`), and is the model for project progress in the portal
- Logo: `layouts/shared/_logo.html.erb`, the road-T mark (the crossbar is a horizon, the stem a road running up to it with lane markings) on a rounded tile, and the lowercase wordmark `techdrive` in Geist 650. Volt tile and ink glyph by default; ink tile and volt glyph where the mark sits on volt. App icons in `public/` are drawn from the same 40-unit geometry: `favicon.ico` (16, 32 and 48px, edges snapped to the pixel grid, no lane marks at 16px), `icon.svg`, `apple-touch-icon.png` (180px) and `icon.png` (512px, the web app manifest and social previews)

## Tokens
App: `app/assets/tailwind/application.css` (`@theme`, the `techdrive-dark` and `techdrive-portal` daisyUI themes and the token block). Public site: `app/assets/tailwind/public-site.css`, block `html:has(> body.lp-site)` (keyed to the body, which Turbo swaps, not to an attribute on `<html>`, which it keeps). The roles:
```css
--ink: #0A0D12;  --graphite: #11151C;  --graphite-2: #191E27;  --night-rule: #272D39;
--fog: #EDF0F4;  --night-muted: #98A2B3;  --night-meta: #7C8597;
--paper: #F5F6F8;  --white: #FFFFFF;  --ink-2: #3A4250;  --muted: #5A6373;  --rule: #E2E5EA;
--volt: #D2FF3C;  /* fills only, always with ink text; never text on light */
--signal: #2B63F5;  --signal-on-ink: #8AB0FF;  --amber: #FF7A1A;  --amber-on-ink: #FFB070;
--font-display: "Bricolage Grotesque";  --font-body: "Geist";  --font-label: "Geist Mono";
--radius-card: 20px;  --radius-panel: 14px;  --radius-input: 12px;
```
Faces are self-hosted (ADR-019) from `app/assets/fonts/`, Fontsource 5.3.0, SIL OFL.

## Surfaces
- Public: an ink header bar (no banner) and an ink footer (logo and line, Services, Explore, Contact and Follow columns, the legal row); ink heroes and title bands; paper content sections alternating with white bands (`.is-band`); one volt closing band (`.lp-close`).
- Admin: ink page and sidebar (a rule between them), graphite surfaces, a "Staff" tag by the logo; muted 15px sidebar links, the active one on graphite in white; screens not built yet listed dimmed with a "Soon" tag; the signed-in person at the sidebar's foot. Dashboards open with a mono date eyebrow, a large greeting and stat cards.
- Portal: the same ink sidebar beside a paper canvas (`techdrive-portal` on `<body>`), white panels with a light rule, ink buttons.
- Sign-in: an ink page with a top bar ("Back to website"), a graphite card ("Welcome back", show-password button, full-width volt "Sign in") over a faint grid, and "New to TechDrive? Get in touch" below.
- Cards are rounded (20px) with a one-pixel rule; dark panels carry a deep shadow. No bevels, no gradient washes, no glows.

## Controls
- Primary: `.lp-btn.lp-btn-primary` / `btn-primary`, volt with ink text, radius 12px, 48px tall (44px for `-sm`), lifts 1px on hover
- Secondary: `.lp-btn`, white with a rule on light bands, an outline on ink bands; `.lp-btn-light` is the ink action on the volt band
- Text links: `.lp-text-link`, ink with a 2px underline that darkens on hover
- Focus: ink rings on light bands, volt rings on ink, signal rings on the portal's paper

## Motion
- Character: quick and quiet. Buttons and cards lift 1px; the hero copy settles once; the demo rows stagger in. Everything is off under reduced motion.
