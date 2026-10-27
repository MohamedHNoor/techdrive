require "rails_helper"

RSpec.describe "Admin pages", type: :request do
  def html = Nokogiri::HTML(response.body)

  before { Page.ensure_system_pages! }

  let(:about) { Page.find_by!(slug: "about") }

  { "the administrator" => :admin, "staff with the content permission" => :staff_content }.each do |who, actor|
    describe who do
      before { sign_in_as(world.public_send(actor)) }

      it "lists the seven pages in site order with their section counts" do
        create_list(:page_section, 2, page: about)

        get admin_pages_path

        expect(response).to have_http_status(:ok)
        expect(html.css("ul[aria-label=Pages] li a").map(&:text)).to eq(Page::SYSTEM_PAGES.values)
        expect(html.at("ul[aria-label=Pages] li:nth-child(2)").text).to include("2 sections", "Draft")
      end

      it "edits the title and search fields" do
        get edit_admin_page_path(about)
        expect(response).to have_http_status(:ok)
        expect(html.text).to include("No sections yet")

        patch admin_page_path(about), params: { page: { title: "About us", seo_title: "About Nodeva Digital", seo_description: "Who we are" } }

        expect(response).to redirect_to(edit_admin_page_path(about))
        expect(flash[:notice]).to eq("Page saved.")
        expect(about.reload).to have_attributes(title: "About us", seo_title: "About Nodeva Digital", seo_description: "Who we are")
      end
    end
  end

  describe "editing" do
    before { sign_in_as(world.admin) }

    it "shows errors for invalid input" do
      patch admin_page_path(about), params: { page: { title: "", seo_title: "a" * 71 } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Title can't be blank")
      expect(html.at("h1").text).to eq("About")
      expect(about.reload.title).to eq("About")
    end

    it "ignores the slug, system flag and status in the params" do
      patch admin_page_path(about), params: { page: { title: "About", slug: "hijack", system: false, status: "published" } }

      expect(about.reload).to have_attributes(slug: "about", system: true, status: "draft")
    end

    it "lists the page's sections in order with their controls" do
      create(:page_section, page: about, heading: "<b>First</b>")
      create(:page_section, page: about, kind: "text", heading: nil, body: "<p>x</p>")

      get edit_admin_page_path(about)

      items = html.css("ol[aria-label='Sections in page order'] > li")
      expect(items.map { it.at("p.font-semibold").text }).to eq([ "<b>First</b>", "Untitled" ])
      expect(items.first.css("button").map(&:text)).to include("Publish", "Move down", "Delete")
      expect(items.first.css("button").map(&:text)).not_to include("Move up")
      expect(items.last.css("button").map(&:text)).to include("Move up")
      expect(html.css("ul[aria-label='Section kinds'] a").size).to eq(11)
    end

    it "counts sections in one query whatever the number of pages with sections" do
      count_queries = lambda do
        queries = 0
        callback = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get admin_pages_path }
        queries
      end

      create(:page_section, page: about)
      baseline = count_queries.call
      Page.where.not(slug: "about").find_each { create(:page_section, page: it) }
      expect(count_queries.call).to eq(baseline)
    end
  end

  it "refuses staff without the content permission" do
    sign_in_as(world.staff_sam)

    get admin_pages_path
    expect(response).to have_http_status(:forbidden)
    patch admin_page_path(about), params: { page: { title: "Hacked" } }
    expect(response).to have_http_status(:forbidden)
    expect(about.reload.title).to eq("About")
  end

  it "gives 404 for an unknown page" do
    sign_in_as(world.admin)
    get edit_admin_page_path(SecureRandom.uuid)
    expect(response).to have_http_status(:not_found)
  end
end
