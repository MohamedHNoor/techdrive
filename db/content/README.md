# Website content

Run `bin/rails runner db/content/populate.rb` to fill an empty development CMS.
The script preserves existing page sections, service copy, settings and links.
Pages with edited titles or SEO, and services with edited SEO or images, are also
left alone. Renamed or deleted services are skipped. Links with edited destinations
are preserved by their existing label. Only untouched draft content is populated.
It is explicit and development-only, and is not part of `db:seed`.

There are no website content screens in the admin (removed 2026-12-05), so
this script and the migrations are how this content changes. The public site is the fixed home page (its copy lives in
`app/views/public/pages/home.html.erb`) plus the legal pages, so the script
seeds only the home page's search title and description, the services shown on
it, the FAQs and the header links (How we work, Services and Client portal are
in-page anchors; Contact opens the enquiry form at `/contact`). The contact
email was supplied by the agency; "Start a project" opens the enquiry form and
"Book a call" emails the agency. No client work,
testimonials or business metrics are fabricated. Legal pages remain drafts.

The JPEGs in `db/content/images/` are illustrative artwork generated with the
built-in image generation tool, then converted to JPEG for smaller downloads.
They are attached through the existing public image validation and storage.
They do not represent real client work.

| Asset | Saved file |
|---|---|
| Websites | `db/content/images/techdrive-websites.jpg` |
| Custom web applications | `db/content/images/techdrive-custom-web-applications.jpg` |
| SaaS development | `db/content/images/techdrive-saas-development.jpg` |
| Client portals and dashboards | `db/content/images/techdrive-client-portals.jpg` |
| API integrations | `db/content/images/techdrive-api-integrations.jpg` |
| Maintenance and support | `db/content/images/techdrive-maintenance.jpg` |
| E-commerce | `db/content/images/techdrive-commerce.jpg` |

## Image prompts

The service-specific replacements below were generated with the built-in image
tool. Each service uses its own image, with alt text describing its subject.

### custom-web-applications

Use case: product-mockup. Asset type: 3:2 wide card image for TechDrive's Custom web applications service. Premium photorealistic 3D studio scene: an unbranded laptop displaying a bespoke business workflow application, with an unmistakable Kanban board of coloured task cards, a small side form and a calendar panel. A few subtle connected panels emerge beside the screen to suggest software tailored to a workflow. Deep midnight navy #0B1220 background, restrained teal #14B8A6 and sky-blue accents, elegant materials, realistic soft lighting, clear readable visual hierarchy but no legible words or numbers. No logos, no watermark, no performance metrics. Concept illustration, not an actual client project. Composition distinct from a generic marketing website.

### saas-development

Use case: product-mockup. Asset type: 3:2 wide card image for TechDrive's SaaS development service. Premium 3D studio illustration of a cloud software product accessible from an unbranded laptop, tablet and phone. All three show a coherent abstract product interface with a prominent app navigation rail, workspace switcher tiles and simple product controls; a softly glowing cloud symbol floats above, suggesting a hosted software service. Midnight navy background with restrained teal, mint and indigo accents, precise realistic devices, spacious polished composition. No readable text, no prices, no numbers, no logos, no watermark. Clearly a cloud product rather than an online shop or marketing website. Illustrative concept only.

### client-portals

Use case: product-mockup. Asset type: 3:2 wide card image for TechDrive's Client portals and dashboards service. Premium 3D studio scene of a desktop monitor showing a secure client workspace: project progress steps, neatly organised document tiles and a message conversation panel. An understated padlock shield and a folder sit beside the monitor; include a small abstract avatar circle in the interface to suggest client-specific access. Deep midnight navy background, teal and sky-blue accents, cloud-white interface details, soft realistic studio light. No readable words, no numbers, no logos, no payment information, no watermark. Concept illustration, not an actual client portal. Distinct emphasis on documents, collaboration and secure access.

### api-integrations

Use case: product-mockup. Asset type: 3:2 wide card image for TechDrive's API integrations service. Premium 3D illustration of several distinct software service modules connected by visible flowing teal and blue data pathways around a central integration hub: an abstract database cylinder, online store shopping-bag tile, email envelope tile and cloud tile. Small paired connector plugs and two-way arrows clearly convey systems exchanging data. No laptop needed. Midnight navy backdrop, restrained teal, mint and sky-blue palette, matte and glass materials, spacious elegant studio composition. No readable text, no letters, no numbers, no logos, no metrics, no watermark. Illustrative concept only, not a real partner integration.

### maintenance

Use case: product-mockup. Asset type: 3:2 wide card image for TechDrive's Website maintenance and support service. Premium 3D studio scene of an unbranded laptop with a website editor on screen, accompanied by a subtle wrench, circular update arrows and a shield with a check mark. Show a small code panel and a page preview side by side, making ongoing website care, updates and issue fixes immediately recognisable. Deep midnight navy background with restrained teal and sky-blue highlights, polished realistic devices and soft studio lighting. No readable words, no percentages or metrics, no numbers, no logos, no watermark. Professional illustrative concept, not an actual client website.

### websites

Use case: product-mockup. Asset type: wide 3:2 service-card illustration for a digital agency. Premium 3D studio render of unbranded desktop monitor and mobile phone displaying a tasteful abstract website layout, no readable text, no logos. Deep midnight navy surroundings, cloud-white interface cards with subtle teal and sky blue accents, soft studio shadows, minimal carefully spaced scene. Illustrative concept only, not a client project, no metrics, no watermark.

### applications (original concept, retained as an earlier version)

Use case: product-mockup. Asset type: wide 3:2 service-card illustration for custom web applications and integrations. Premium 3D studio render of floating application interface panels with abstract tables, simple form controls and connected modular tiles, no readable text, no numbers, no logos, no performance charts. Midnight navy background with restrained teal, mint and indigo highlights, realistic glass and matte surfaces, spacious professional composition. Illustrative concept only, not a client project, no watermark.

### commerce

Use case: product-mockup. Asset type: wide 3:2 service-card illustration for e-commerce development. Premium 3D studio render of an unbranded laptop and phone showing an abstract online shop with neutral ceramic object thumbnails, product tiles and a shopping bag icon, no readable words, no prices, no logos. Midnight navy studio background with teal and sky blue accents, elegant soft light, restrained clean composition. Illustrative concept only, not a client store, no watermark.

