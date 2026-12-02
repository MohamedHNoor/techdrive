# Search and social metadata for public pages: JSON-LD built only from saved
# settings and published records, escaped so stored text can't leave the
# script element (to_json escapes <, > and & as < and friends).
module SeoHelper
  def json_ld(data)
    tag.script(json_escape(data.to_json).html_safe, type: "application/ld+json", nonce: content_security_policy_nonce)
  end

  def agency_json_ld(settings)
    logo = "#{request.base_url}/icon.png"
    business = {
      "@type" => "ProfessionalService", "name" => settings.agency_name, "url" => root_url, "logo" => logo, "image" => logo,
      "description" => settings.default_seo_description.presence,
      "areaServed" => { "@type" => "Country", "name" => "New Zealand" },
      "email" => settings.contact_email.presence, "telephone" => settings.phone.presence,
      "address" => settings.address.presence, "sameAs" => settings.social_links.map { it["url"] }.presence
    }.compact
    website = { "@type" => "WebSite", "name" => settings.agency_name, "url" => root_url }

    json_ld("@context" => "https://schema.org", "@graph" => [ business, website ])
  end

  def faq_page_json_ld(faqs)
    json_ld("@context" => "https://schema.org", "@type" => "FAQPage", "mainEntity" => faqs.map do |faq|
      { "@type" => "Question", "name" => faq.question,
        "acceptedAnswer" => { "@type" => "Answer", "text" => faq.answer.to_plain_text.squish } }
    end)
  end
end
