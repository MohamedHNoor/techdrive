require "rails_helper"

RSpec.describe "Admin page sections", type: :request do
  def html = Nokogiri::HTML(response.body)

  let(:page) { create(:page, title: "Home") }

  describe "a content manager" do
    before { sign_in_as(world.staff_content) }

    it "adds a section of every kind with its own fields" do
      image = create(:media_asset, title: "Laptop")
      values = {
        "hero" => { heading: "Digital products that drive real business growth.", subheading: "We design and develop.",
                    cta_label: "Start a Project", cta_url: "/contact", secondary_cta_label: "View Our Work",
                    secondary_cta_url: "/portfolio", media_asset_id: image.id },
        "intro" => { heading: "About", body: "<p>We are a studio.</p>" },
        "highlights" => { heading: "Highlights", subheading: "Short", item_rows: { "0" => { title: "Fast", description: "Quick" } } },
        "services" => { heading: "Services", subheading: "What we do" },
        "featured_portfolio" => { heading: "Work", subheading: "Selected" },
        "process_steps" => { heading: "Process", item_rows: { "0" => { title: "Discover", description: "" } } },
        "reasons" => { heading: "Why us", item_rows: { "0" => { title: "Honest", description: "No invented numbers" } } },
        "testimonials" => { heading: "Clients say" },
        "faqs" => { heading: "Questions" },
        "cta" => { heading: "Start a project", body: "<p>Talk to us.</p>", cta_label: "Contact", cta_url: "/contact" },
        "text" => { body: "<h2>Terms</h2><p>These terms apply.</p>" }
      }

      values.each do |kind, attributes|
        get new_admin_page_section_path(page, kind:)
        expect(response).to have_http_status(:ok), kind

        expect { post admin_page_sections_path(page, kind:), params: { page_section: attributes } }
          .to change(page.page_sections, :count).by(1), "#{kind}: #{html.at("[role=alert]")&.text}"
        expect(response).to redirect_to(edit_admin_page_path(page, anchor: "sections"))
      end

      sections = page.page_sections.reload
      expect(sections.map(&:kind)).to eq(values.keys)
      expect(sections.map(&:status).uniq).to eq([ "draft" ])
      expect(sections.first).to have_attributes(media_asset: image, cta_url: "/contact")
      expect(sections.find_by!(kind: "process_steps").items).to eq([ { "title" => "Discover", "description" => "" } ])
      expect(sections.find_by!(kind: "text").body.to_plain_text).to include("These terms apply.")
    end

    it "says the hero image is not shown on the homepage" do
      get new_admin_page_section_path(page, kind: "hero")

      expect(html.text).to include("Not shown on the homepage, where the hero shows the interactive demo.",
                                   "The homepage hero shows the interactive demo; on other pages an image shows on desktop.")
    end

    it "shows only the fields the kind uses" do
      get new_admin_page_section_path(page, kind: "services")

      expect(html.at("#page_section_heading")).to be_present
      expect(html.at("#page_section_subheading")).to be_present
      expect(html.at("#page_section_cta_url")).to be_nil
      expect(html.at("trix-editor")).to be_nil
      expect(html.at("#page_section_items")).to be_nil

      get new_admin_page_section_path(page, kind: "reasons")
      expect(html.css("input[name^='page_section[item_rows]'][name$='[title]']").size).to eq(8)
    end

    it "ignores fields the kind doesn't use and never changes the kind" do
      post admin_page_sections_path(page, kind: "services"), params: { page_section: { heading: "Services", cta_url: "/x", body: "<p>x</p>", kind: "hero" } }
      section = page.page_sections.sole

      expect(section).to have_attributes(kind: "services", cta_url: nil)
      expect(section.body.body).to be_blank

      patch admin_page_section_path(page, section), params: { kind: "hero", page_section: { heading: "Our services", kind: "hero" } }
      expect(section.reload).to have_attributes(kind: "services", heading: "Our services")
    end

    it "shows errors for an unsafe link, a raw image and too many items" do
      post admin_page_sections_path(page, kind: "cta"),
           params: { page_section: { heading: "Go", cta_label: "Click", cta_url: "javascript:alert(1)", body: %(<img src="https://tracker.example/p.png">) } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Cta url must be a path like /services or an https:// address",
                                                      "Body can't contain images; use the media library")

      rows = (0..8).to_h { [ it.to_s, { title: "Step #{it}", description: "" } ] }
      post admin_page_sections_path(page, kind: "process_steps"), params: { page_section: { heading: "Process", item_rows: rows } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Items can't be more than 8")
      expect(html.at("[role=alert] a[href='#page_section_items']")).to be_present
      expect(page.page_sections.count).to eq(0)
    end

    it "refuses an image id that isn't in the media library" do
      post admin_page_sections_path(page, kind: "hero"), params: { page_section: { heading: "Hero", media_asset_id: SecureRandom.uuid } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Media asset must be an image from the media library")
    end

    it "edits and deletes a section" do
      section = create(:page_section, page:, kind: "process_steps", heading: "Process", items: [ { "title" => "Discover", "description" => "" } ])

      get edit_admin_page_section_path(page, section)
      expect(html.at("input[name='page_section[item_rows][0][title]']")["value"]).to eq("Discover")

      patch admin_page_section_path(page, section),
            params: { page_section: { heading: "How we work", item_rows: { "0" => { title: "Discover", description: "Goals" }, "1" => { title: "Build", description: "" } } } }
      expect(response).to redirect_to(edit_admin_page_path(page, anchor: "sections"))
      expect(section.reload.items.map { it["title"] }).to eq(%w[ Discover Build ])

      expect { delete admin_page_section_path(page, section) }.to change(PageSection, :count).by(-1)
      expect(flash[:notice]).to eq("Section deleted.")
    end

    it "gives 404 for an unknown kind or another page's section" do
      get new_admin_page_section_path(page, kind: "gallery")
      expect(response).to have_http_status(:not_found)

      post admin_page_sections_path(page, kind: "gallery"), params: { page_section: { heading: "x" } }
      expect(response).to have_http_status(:not_found)

      other = create(:page_section)
      get edit_admin_page_section_path(page, other)
      expect(response).to have_http_status(:not_found)
      delete admin_page_section_path(page, other)
      expect(response).to have_http_status(:not_found)
      expect(other.reload).to be_present
    end
  end

  it "refuses staff without the content permission" do
    section = create(:page_section, page:)
    sign_in_as(world.staff_sam)

    get new_admin_page_section_path(page, kind: "intro")
    expect(response).to have_http_status(:forbidden)
    post admin_page_sections_path(page, kind: "intro"), params: { page_section: { heading: "x" } }
    expect(response).to have_http_status(:forbidden)
    patch admin_page_section_path(page, section), params: { page_section: { heading: "Hacked" } }
    expect(response).to have_http_status(:forbidden)
    delete admin_page_section_path(page, section)
    expect(response).to have_http_status(:forbidden)
    expect(section.reload.heading).to eq("About the agency")
  end
end
