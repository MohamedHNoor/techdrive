# Design: TechDrive

The locked system for the public site (layouts/public). Every Hallmark run reads this first and pages share it. Change it on purpose; the file is the rule. The admin, portal and sign-in screens keep the app theme in `app/assets/tailwind/application.css`.

## System
- Genre: modern-minimal
- Shape of the first page: Narrative Workflow (Corridor hero on /, Banner title band on every supporting page)
- Theme: Cobalt
- Axes: light/grotesk-sans/cool · posture: restrained
- Signature: the character field (`field_controller.js`), sorting raw enquiries into resolved rows: behind the hero corridor, beside intros, in the closing graphite band
- Logo: `layouts/shared/_logo.html.erb`, the TechDrive mark (a forward-cut tile holding a T: a TD monogram) and the wordmark "Tech" bold plus "Drive" regular in Space Grotesk. The mark takes the theme's primary and the wordmark the current text colour

## Tokens
`app/assets/tailwind/public-site.css`, block `html[data-scheme="lp"]`, is the source of truth. The roles:
```css
html[data-scheme="lp"] {
  --color-paper: oklch(98.6% 0.005 250);  --color-paper-2: oklch(96.2% 0.008 252);  --color-paper-3: oklch(93% 0.011 252);
  --color-ink: oklch(21% 0.028 262);  --color-ink-2: oklch(36% 0.022 260);  --color-muted: oklch(50% 0.018 258);  --color-rule: oklch(90% 0.009 252);
  --color-graphite: oklch(21% 0.024 262);  --color-graphite-ink: oklch(93% 0.010 250);
  --color-accent: oklch(52% 0.19 258);  --color-accent-ink: oklch(98.6% 0.005 250);  --color-focus: oklch(52% 0.19 258);
  --font-display: "Familjen Grotesk", system-ui, sans-serif;  --font-body: "IBM Plex Sans", system-ui, sans-serif;
  --font-wordmark: "Space Grotesk", system-ui, sans-serif;  /* the outlier: logo and footer mast only */
  --radius-card: 8px;  --radius-input: 6px;  --cut: 8px;  --cut-l: 16px;  --cell-w: 8px;  --cell-h: 16px;
  --shadow-card: 0 1px 2px oklch(21% 0.028 262 / 0.06);
}
```
The spacing scale, type scale (`--text-*`), section gaps, easings and durations live in the same block. Faces are self-hosted (ADR-019) from `app/assets/fonts/`.

## Surfaces
- Paper for most sections, paper-2 for the alternating band (`.is-band`) and the footer, graphite for the closing call to action only.
- Panels are cut, not rounded: `corner-shape: bevel` inside `@supports`, `--cut` and `--cut-l`. Hairline rules (`--color-rule`) separate rows; no cards inside cards.
- Service images run in the graphite duotone; one cobalt signal per screen.

## Controls
- Primary: `.lp-btn.lp-btn-primary`, a cobalt keycap · radius 6px · 48px tall (40px for `-sm`) · presses down 2px
- Secondary: `.lp-btn`, a paper keycap on the same radius and height · `.lp-btn-light` on graphite
- Text links: `.lp-text-link`, ink with a hairline underline that turns cobalt

## Motion
- Character: calm. The field animates at 30fps only while on screen and visible, and has a Pause motion toggle. No scroll reveals except the service rows. Under reduced motion the field draws once and stays still.

## Exports
`app/assets/tailwind/public-site.css` in this project. Tailwind, DTCG or shadcn blocks are added here on request.
