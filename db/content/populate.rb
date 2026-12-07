# Run explicitly with bin/rails runner db/content/populate.rb. Existing content
# is preserved; this fills the empty development CMS without resetting it.
abort "This content script is for the development database only." unless Rails.env.development?

ApplicationRecord.transaction do
  Page.ensure_system_pages!
  Service.seed_defaults!

  settings = SiteSetting.instance
  defaults = {
    contact_email: "info@techdrive.dev",
    default_seo_title: "TechDrive | Websites & Custom Software",
    default_seo_description: "Websites, web applications and practical software for your business. Explore TechDrive's services and start a conversation about your next project."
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
      record.file = { io: File.open(Rails.root.join("db/content/images/techdrive-#{key}.jpg")), filename: "techdrive-#{key}.jpg", content_type: "image/jpeg" }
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
                              seo_title: "#{name} | TechDrive", seo_description: summary.truncate(160),
                              image_alt: images.fetch(image_key).alt_text, status: "published")
    service.image = { io: File.open(Rails.root.join("db/content/images/techdrive-#{image_key}.jpg")),
                      filename: "techdrive-#{image_key}.jpg", content_type: "image/jpeg" }
    service.save!
  end

  page_content = {
    "home" => {
      seo_title: "Web Design & Custom Software in New Zealand | TechDrive",
      seo_description: "Losing enquiries, re-typing jobs or chasing client updates? TechDrive builds websites, custom software and client portals that fix it for NZ businesses.",
      # The home page is a fixed design (public/pages/home); its record only carries SEO.
      sections: []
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

  # The header links to the home page's sections and the enquiry form. (The old
  # design's links are removed by the ReplaceOldHeaderLinks migration.)
  header = { "How we work" => "/#how", "Services" => "/#services", "Client portal" => "/#portal", "Contact" => "/contact" }
  header.each do |label, url|
    next if NavigationLink.exists?(location: "header", label:)

    NavigationLink.find_or_create_by!(location: "header", url:) { |link| link.assign_attributes(label:, status: "published") }
  end

  # The design's order, when the header holds just these links, untouched.
  links = NavigationLink.for_location("header").to_a
  if links.map { [ it.label, it.url ] }.sort == header.to_a.sort
    links.sort_by { header.keys.index(it.label) }.each_with_index { |link, index| link.update!(position: index + 1) }
  end
end

puts "Filled untouched development CMS content; existing edits were preserved."
puts "No portfolio, testimonial or legal content was published by this script."
