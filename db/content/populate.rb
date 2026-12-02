# Run explicitly with bin/rails runner db/content/populate.rb. Existing content
# is preserved; this fills the empty development CMS without resetting it.
abort "This content script is for the development database only." unless Rails.env.development?

ApplicationRecord.transaction do
  Page.ensure_system_pages!
  Service.seed_defaults!

  settings = SiteSetting.instance
  defaults = {
    contact_email: "info@nodevadigital.co.nz",
    default_seo_title: "Nodeva Digital | Websites & Custom Software",
    default_seo_description: "Websites, web applications and practical software for your business. Explore Nodeva Digital's services and start a conversation about your next project."
  }
  settings.update!(defaults.select { |attribute, _| settings.public_send(attribute).blank? })

  image_details = {
    "websites" => [ "Website design illustration", "Illustrative website layouts on a desktop monitor and mobile phone" ],
    "custom-web-applications" => [ "Custom web application workflow", "A laptop showing a custom workflow application with task cards, forms and a calendar" ],
    "saas-development" => [ "Cloud software product", "A cloud-hosted software product shown across a laptop, tablet and phone" ],
    "client-portals" => [ "Secure client workspace", "A client workspace with project progress, shared documents and messages" ],
    "api-integrations" => [ "Connected business systems", "A central integration hub connecting a database, online shop, email and cloud services" ],
    "maintenance" => [ "Website care and updates", "A website editor with code, update arrows, a wrench and a security shield" ],
    "commerce" => [ "E-commerce development illustration", "Illustrative online shop layouts on a laptop and mobile phone" ]
  }
  images = image_details.to_h do |key, (title, alt_text)|
    asset = MediaAsset.find_or_create_by!(title:) do |record|
      record.alt_text = alt_text
      record.file = { io: File.open(Rails.root.join("db/content/images/nodeva-#{key}.jpg")), filename: "nodeva-#{key}.jpg", content_type: "image/jpeg" }
    end
    [ key, asset ]
  end

  service_copy = {
    "Business websites" => [ "websites", "A clear, responsive website that tells your story and makes it easy for customers to take the next step.",
      "Your website should make your business easy to understand. We shape the structure, design and content around what your customers need to know.",
      "From service pages to enquiry journeys, we build responsive websites with accessible layouts, clear navigation and content you can manage.",
      "We start by agreeing your goals, required pages and content, then plan the design, development and launch together." ],
    "Custom web applications" => [ "custom-web-applications", "Purpose-built tools that simplify workflows and bring the information your team needs into one place.",
      "When spreadsheets and disconnected tools slow you down, a custom web application can give your team a clearer way to work.",
      "We map the workflow with you, identify the essential features and build an application around the people who will use it.",
      "Projects can include forms, dashboards, reporting and integrations, with the scope and access rules agreed before development." ],
    "SaaS development" => [ "saas-development", "Turn a product idea into a focused web application, with a clear path from the first useful release to future improvements.",
      "A useful software product starts with a specific problem and the people who need it solved.",
      "We help define the core journey, design the interface and build the first release without adding features that do not yet earn their place.",
      "Account flows, product features and any subscription or integration needs are scoped around your product's requirements." ],
    "E-commerce development" => [ "commerce", "Online shopping experiences with clear product information, straightforward navigation and a considered checkout journey.",
      "Make it easier for customers to find the right product and understand what they are buying.",
      "We plan online stores around your catalogue, customers and day-to-day operations, from product pages to order-related integrations.",
      "The platform, payment options, shipping requirements and content responsibilities are agreed as part of the project scope." ],
    "Client portals and dashboards" => [ "client-portals", "Give clients and teams a clear, secure place to view information, share updates and keep work moving.",
      "A client portal can bring project information, documents and updates into one organised place.",
      "We design dashboards and portal journeys around what each user needs to see and do, with access rules built into the application.",
      "The project starts with the information you want to share, who can access it and how it fits your existing workflow." ],
    "API integrations" => [ "api-integrations", "Connect the tools you already use so information can move between systems with less manual re-entry.",
      "Your business tools should work together where it makes sense.",
      "We review the available APIs and the information that needs to move, then build integrations with clear validation and useful failure handling.",
      "Feasibility, third-party access, data ownership and any ongoing platform costs are checked before the integration is scoped." ],
    "Website maintenance and support" => [ "maintenance", "Keep your website useful with planned updates, content improvements and technical support scoped to your needs.",
      "A website needs attention after launch as your business and its content change.",
      "We can help with agreed updates, issue investigation and improvements to existing websites and applications.",
      "Support arrangements, responsibilities and response expectations are agreed individually so you know what is included." ]
  }
  service_copy.each do |name, (image_key, summary, *paragraphs)|
    service = Service.find_by(name:)
    next unless service&.draft? && service.summary.blank? && service.description.blank? &&
      service.seo_title.blank? && service.seo_description.blank? && !service.image.attached?

    service.assign_attributes(summary:, description: paragraphs.map { "<p>#{it}</p>" }.join,
                              seo_title: "#{name} | Nodeva Digital", seo_description: summary.truncate(160),
                              image_alt: images.fetch(image_key).alt_text, status: "published")
    service.image = { io: File.open(Rails.root.join("db/content/images/nodeva-#{image_key}.jpg")),
                      filename: "nodeva-#{image_key}.jpg", content_type: "image/jpeg" }
    service.save!
  end

  steps = [
    { "title" => "Discover", "description" => "We discuss your business, your audience and the problem you want to solve, then agree the priorities." },
    { "title" => "Plan & design", "description" => "We define the scope and map the key pages or workflows, so you can review the direction before development." },
    { "title" => "Build & review", "description" => "We develop the agreed features and share work for feedback, keeping the experience clear and practical." },
    { "title" => "Launch & improve", "description" => "We check the finished experience, prepare for launch and agree what happens next for support and improvements." }
  ]
  reasons = [
    { "title" => "Business needs first", "description" => "We start with the work your website or software needs to do, then choose an approach that fits." },
    { "title" => "Clear scope and communication", "description" => "Priorities, deliverables and responsibilities are agreed together, with space for review along the way." },
    { "title" => "Considered from the start", "description" => "Responsive layouts, accessibility and maintainable code are part of the build, not finishing touches." }
  ]
  page_content = {
    "home" => {
      seo_title: "Web Design & Custom Software in New Zealand | Nodeva Digital",
      seo_description: "Losing enquiries, re-typing jobs or chasing client updates? Nodeva Digital builds websites, custom software and client portals that fix it for NZ businesses.",
      sections: [
        { kind: "hero", heading: "Fix the website and admin problems holding your business back.",
          subheading: "We design and build websites, custom software and integrations for businesses in New Zealand and beyond, so enquiries get answered, jobs are entered once and clients can see progress.",
          cta_label: "Start a Project", cta_url: "/contact", secondary_cta_label: "Explore Our Services", secondary_cta_url: "/services" },
        { kind: "intro", heading: "The problems we help businesses solve.",
          body: "<p>A website that gets visitors but few enquiries. Admin re-typed across spreadsheets, invoices and email. Clients asking for updates because they can't see progress. Tools that don't talk to each other.</p><p>Nodeva Digital is a web design and software development agency. We start by understanding where time, enquiries or information are being lost in your business, then build the website, application or integration that fixes it.</p>" },
        { kind: "services", heading: "A service for each problem.", subheading: "From a website that turns visitors into enquiries to the software and integrations behind your day-to-day work." },
        { kind: "featured_portfolio", heading: "Selected work", subheading: "A closer look at the projects we build.", status: "draft" },
        { kind: "process_steps", heading: "How we fix it, step by step.", subheading: "A clear process with practical decisions and regular review, so you know what is being solved at each stage.", items: steps },
        { kind: "reasons", heading: "Thoughtful work. Practical decisions.", subheading: "A useful digital product needs more than a polished first impression.", items: reasons },
        { kind: "testimonials", heading: "Client perspectives", subheading: "Feedback shared with permission from our clients.", status: "draft" },
        { kind: "faqs", heading: "Common questions about websites and custom software.", subheading: "Straight answers to help you decide what to fix first." },
        { kind: "cta", heading: "Tell us what is slowing your business down.", body: "<p>Missed enquiries, repeated admin or clients chasing updates: describe the problem and we can talk through practical ways to fix it and what a useful first version could look like.</p>", cta_label: "Start a Project", cta_url: "/contact" }
      ]
    },
    "about" => {
      seo_title: "About Nodeva Digital | Websites & Software",
      seo_description: "Learn how Nodeva Digital approaches websites and custom software, with a focus on your business, clear communication and practical decisions.",
      sections: [
        { kind: "intro", heading: "Digital work with a clear purpose.", body: "<p>Nodeva Digital designs and develops websites and custom software for businesses in New Zealand and beyond.</p><p>We believe a digital product should be useful to the people who rely on it. That means understanding your goals, making the experience clear and building a foundation you can keep working with.</p>" },
        { kind: "reasons", heading: "How we approach the work", items: reasons },
        { kind: "cta", heading: "Let's understand your next step.", body: "<p>Share what you are working towards, and we can explore whether a website, application or integration is the right fit.</p>", cta_label: "Talk about your project", cta_url: "/contact" }
      ]
    },
    "process" => {
      seo_title: "Our Process | Nodeva Digital",
      seo_description: "From discovery and design to development and launch, see how Nodeva Digital plans and builds your website or software project.",
      sections: [
        { kind: "intro", heading: "Clarity at every stage.", body: "<p>We start with a conversation about the outcome you need. Together we define the scope, the content and the decisions that will guide the work.</p><p>The process gives you opportunities to review the direction before launch, while keeping the build focused on what is useful now.</p>" },
        { kind: "process_steps", heading: "From first conversation to launch", items: steps },
        { kind: "cta", heading: "Start with a conversation.", body: "<p>You do not need a finished brief. Tell us what you want to improve, and we can work through the questions together.</p>", cta_label: "Start a Project", cta_url: "/contact" }
      ]
    },
    "pricing" => {
      seo_title: "Project Pricing | Nodeva Digital",
      seo_description: "Get a tailored quote for your website, application or integration. Project scope, deliverables and commercial terms are agreed before work begins.",
      sections: [
        { kind: "intro", heading: "A quote shaped around the work.", body: "<p>Every project has different goals, content and technical requirements. We provide a tailored proposal after understanding the scope, rather than quoting a price without knowing what you need.</p><p>The proposal sets out the agreed deliverables, responsibilities, commercial terms and next steps before work begins.</p>" },
        { kind: "highlights", heading: "What helps us prepare a useful quote", items: [
          { "title" => "Your goals", "description" => "What should the website or software help your customers or team do?" },
          { "title" => "The scope", "description" => "Key pages, features, content and any systems that need to connect." },
          { "title" => "Your priorities", "description" => "Any target dates, budget considerations and the most useful first release." }
        ] },
        { kind: "cta", heading: "Let's scope the right first step.", body: "<p>Share what you have in mind and we can discuss the information needed for a tailored proposal.</p>", cta_label: "Request a project quote", cta_url: "/contact" }
      ]
    },
    "contact" => {
      seo_title: "Contact Nodeva Digital | Start a Project",
      seo_description: "Have a website or software project in mind? Contact Nodeva Digital to discuss your goals and next steps.",
      sections: [
        { kind: "intro", heading: "Tell us what you have in mind.", body: "<p>Whether you are planning a new website, improving a workflow or exploring a software idea, we would like to hear about it.</p><p>Use the email link below to introduce your business, what you want to achieve and any timing or budget considerations. It is fine if you are still working out the details.</p>" }
      ]
    }
  }
  faq_copy = {
    "My website gets visitors but few enquiries. What can help?" =>
      "<p>Usually a mix of clearer messaging, an obvious next step on every page and an enquiry form that is quick to use on a phone. We review how your current site guides visitors and recommend the changes most likely to help, whether that means improving the existing site or building a new one.</p>",
    "How do I stop re-typing the same job into several tools?" =>
      "<p>We look at where each piece of information is entered today, then either connect the tools you already use through their APIs or build a custom application where the work is entered once and shared with the rest.</p>",
    "Do I need custom software, or can my existing tools be connected?" =>
      "<p>Connecting the tools you already pay for is often the simpler first step. Custom software makes sense when your process is specific to your business and off-the-shelf tools force workarounds. We recommend the smaller option when it does the job.</p>",
    "Can you improve my current website instead of rebuilding it?" =>
      "<p>Yes, when the existing site is a sound base. We can improve its content, structure, speed and accessibility, and look after it with ongoing maintenance. If a rebuild is the better option, we explain why before you decide.</p>",
    "How can clients see project progress without emailing me?" =>
      "<p>A secure client portal can show each project's status, shared files and approvals in one place, so clients check progress themselves and decisions are recorded.</p>",
    "How much does a website or custom app cost?" =>
      "<p>It depends on the scope, content and integrations involved, so we don't publish fixed prices. After a conversation about what you need, we send a tailored proposal with the deliverables, responsibilities and commercial terms agreed before work begins.</p>",
    "Do you work with businesses outside New Zealand?" =>
      "<p>Yes. We work with businesses in New Zealand and overseas, with communication and project updates handled online.</p>"
  }
  unless Faq.exists?
    faq_copy.each { |question, answer| Faq.create!(question:, answer:, status: "published") }
  end

  page_content.each do |slug, content|
    page = Page.find_by!(slug:)
    next if page.page_sections.exists? || page.published? || page.seo_title.present? || page.seo_description.present? ||
      page.title != Page::SYSTEM_PAGES.fetch(slug)

    page.update!(content.except(:sections).merge(status: "published"))
    content.fetch(:sections).each_with_index do |attributes, index|
      page.page_sections.create!({ status: "published", position: index + 1 }.merge(attributes))
    end
  end

  { "header" => { "Home" => "/", "Services" => "/services", "About" => "/about", "Process" => "/process", "Pricing" => "/pricing", "Contact" => "/contact" } }.each do |location, links|
    links.each do |label, url|
      next if NavigationLink.exists?(location:, label:)

      NavigationLink.find_or_create_by!(location:, url:) { |link| link.assign_attributes(label:, status: "published") }
    end
  end
end

puts "Filled untouched development CMS content; existing edits were preserved."
puts "No portfolio, testimonial or legal content was published by this script."
