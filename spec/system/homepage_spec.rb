require "rails_helper"

RSpec.describe "CMS homepage", type: :system do
  after do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
    page.current_window.resize_to(1400, 1400)
  end

  it "shows content and the interactive demo on desktop and phone, and reaches the contact page" do
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "hero", heading: "Digital products that work for you", status: "published",
                          media_asset: create(:media_asset), cta_label: "Start a Project", cta_url: "/contact")
    create(:page_section, page: home, kind: "services", heading: "Explore our services", status: "published")
    create(:service, :with_image, name: "Business websites", status: "published")
    create(:page, slug: "contact", title: "Contact", status: "published")
    SiteSetting.instance.update!(contact_email: "info@nodevadigital.co.nz")

    page.current_window.resize_to(1400, 1000)
    visit root_path
    expect(page).to have_css("h1", text: "Digital products that work for you")
    expect(page).to have_text("Interactive demo · example data")
    expect(page).to have_no_css("picture")
    expect(page).to have_link("Explore service: Business websites", href: "/services/business-websites")

    page.current_window.resize_to(375, 812)
    visit root_path
    expect(page).to have_button("Example problem", text: "Enquiries")
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be(true)
    click_link "Start a Project"
    expect(page).to have_css("h1", text: "Contact")
    expect(page).to have_link("Email info@nodevadigital.co.nz", href: "mailto:info@nodevadigital.co.nz")
  end

  it "switches demo scenarios with tabs and the keyboard, and flips between problem and solution" do
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "hero", heading: "Built around your business", status: "published")

    visit root_path
    within("#demo-panel-enquiries") do
      expect(page).to have_text("No reply")
      expect(page).to have_no_text("Quote sent")
    end

    click_button "With Nodeva"
    expect(page).to have_css("button[aria-pressed='true']", text: "With Nodeva")
    within("#demo-panel-enquiries") { expect(page).to have_text("Quote sent") }

    click_button "Job admin"
    expect(page).to have_css("#demo-panel-jobs", text: "Synced")
    expect(page).to have_no_css("#demo-panel-enquiries")

    find("[role='tab'][aria-selected='true']").send_keys(:arrow_right)
    expect(page).to have_css("[role='tab'][aria-selected='true']", text: "Client updates")
    expect(page.evaluate_script("document.activeElement.id")).to eq("demo-tab-clients")
    expect(page).to have_css("#demo-panel-clients", text: "4 of 4")
    expect(page).to have_css("#demo-panel-clients", text: "All on track")
    expect(page).to have_css("[aria-live='polite']", text: "Showing it solved with Nodeva", visible: :all)

    click_button "The problem"
    expect(page).to have_css("#demo-panel-clients", text: "4 need attention")
    expect(page).to have_no_css("#demo-panel-clients", text: "All on track")
  end

  it "picks demo scenarios from a dropdown on a phone" do
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "hero", heading: "Built around your business", status: "published")
    page.current_window.resize_to(375, 812)

    visit root_path
    expect(page).to have_no_css("[role='tablist']", visible: :visible)
    click_button "Example problem"
    expect(page).to have_css(".lp-demo-picker-toggle[aria-expanded='true']")
    page.send_keys(:escape)
    expect(page).to have_no_css("#demo-picker-menu", visible: :visible)

    click_button "Example problem"
    within("#demo-picker-menu") { click_button "Client updates" }

    expect(page).to have_no_css("#demo-picker-menu", visible: :visible)
    expect(page).to have_button("Example problem", text: "Client updates")
    expect(page).to have_css("#demo-panel-clients", text: "Client chasing")
    expect(page).to have_no_css("#demo-panel-enquiries")
    expect(find("[role='tab'][aria-selected='true']", visible: :all)[:id]).to eq("demo-tab-clients")
    expect(page.evaluate_script("document.activeElement.classList.contains('lp-demo-picker-toggle')")).to be(true)
  end

  it "reveals service cards on scroll and keeps them visible when returning from a service" do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "no-preference" } ])
    page.current_window.resize_to(1400, 700)
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "hero", heading: "Built around your business", status: "published")
    create(:page_section, page: home, kind: "services", heading: "Our services", status: "published")
    services = create_list(:service, 6, :with_image, status: "published")

    visit root_path
    expect(page).to have_css(".service-grid > li.reveal-pending", visible: :all)
    page.execute_script("document.querySelector('.service-grid > li:last-child').scrollIntoView({ block: 'center' })")
    expect(page).to have_css(".service-grid > li:last-child.is-revealed")

    click_link "Explore service: #{services.last.name}"
    expect(page).to have_css("h1", text: services.last.name)
    page.go_back

    expect(page).to have_current_path(root_path)
    expect(page).to have_css(".service-grid > li:last-child")
    expect(page).to have_no_css(".service-grid > li:last-child.reveal-pending:not(.is-revealed)", visible: :all)
  end

  it "shows all content with a static hero demo when reduced motion is requested" do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "hero", heading: "Useful digital products", status: "published", media_asset: create(:media_asset))
    create(:page_section, page: home, kind: "services", heading: "Explore our services", status: "published")
    create(:service, :with_image, status: "published")

    visit root_path

    expect(page).to have_css("h1", text: "Useful digital products")
    expect(page).to have_no_css(".reveal-pending", visible: :all)
    expect(page.evaluate_script("getComputedStyle(document.querySelector('.hero-art')).animationName")).to eq("none")
    expect(page.evaluate_script("getComputedStyle(document.querySelector('.hero-copy h1')).animationName")).to eq("none")
  end

  context "with populated development content" do
    before do
      allow(Rails.env).to receive(:development?).and_return(true)
      load Rails.root.join("db/content/populate.rb")
    end

    it "keeps every public destination usable and dark on desktop and phone" do
      [ [ 1400, 1000 ], [ 375, 812 ] ].each do |width, height|
        page.current_window.resize_to(width, height)

        %w[/ /services /services/business-websites /about /process /pricing /contact].each do |path|
          visit path
          expect(page).to have_css("html[data-theme='nodeva-dark']")
          expect(page).to have_css("main h1", count: 1)
          expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be(true)
        end
        expect(page).to have_link("Email info@nodevadigital.co.nz", href: "mailto:info@nodevadigital.co.nz")
      end
    end

    it "exposes service details on keyboard focus and keeps them visible on touch screens" do
      visit services_path
      card = find(".service-card", match: :first)
      link = card.find("a")
      page.execute_script("arguments[0].focus()", link)
      expect(card).to have_css(".service-card-content", style: { opacity: "1" })
      link.send_keys(:enter)
      expect(page).to have_css("h1", text: "Business websites")

      page.current_window.resize_to(375, 812)
      page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
      visit services_path
      expect(page).to have_css(".service-card-content", style: { opacity: "1" })
      click_link "Explore service: Business websites"
      expect(page).to have_css("h1", text: "Business websites")
    ensure
      page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    end
  end
end
