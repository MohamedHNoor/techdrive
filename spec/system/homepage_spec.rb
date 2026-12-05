require "rails_helper"

RSpec.describe "Home page", type: :system do
  after do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
    page.current_window.resize_to(1400, 1400)
  end

  it "shows the fixed design on desktop and phone, with service cards as text and the agency's email as the action" do
    create(:service, :with_image, name: "Business websites", status: "published")
    SiteSetting.instance.update!(contact_email: "info@techdrive.co.nz")

    page.current_window.resize_to(1400, 1000)
    visit root_path
    expect(page).to have_css("h1", text: "Software built to keep you moving.")
    expect(page).to have_text("An example client view")
    expect(page).to have_css(".lp-live-rows .lp-track[role='img'][aria-label='Build, stage 3 of 4']", count: 2)
    expect(page).to have_css("ul.lp-bento h3", text: "Business websites")
    expect(page).to have_no_link("Business websites")
    expect(page).to have_link("Book a call", href: "mailto:info@techdrive.co.nz?subject=Book%20a%20call")

    page.current_window.resize_to(375, 812)
    visit root_path
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be(true)
    expect(page).to have_link("Start a project", href: "mailto:info@techdrive.co.nz?subject=New%20project", minimum: 1)

    click_link "See how we work"
    expect(page.evaluate_script("location.hash")).to eq("#how")
    expect(page.evaluate_script("document.activeElement.id")).to eq("how")
  end

  it "shows everything without motion when reduced motion is requested" do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    create(:service, :with_image, status: "published")

    visit root_path

    expect(page).to have_css("h1", text: "Software built to keep you moving.")
    expect(page).to have_no_css(".reveal-pending", visible: :all)
    expect(page.evaluate_script("getComputedStyle(document.querySelector('.lp-live')).animationName")).to eq("none")
    expect(page.evaluate_script("getComputedStyle(document.querySelector('.hero-copy h1')).animationName")).to eq("none")
  end

  context "with populated development content" do
    before do
      allow(Rails.env).to receive(:development?).and_return(true)
      load Rails.root.join("db/content/populate.rb")
    end

    it "keeps the home page usable and dark on desktop and phone, with header links to its own sections" do
      [ [ 1400, 1000 ], [ 375, 812 ] ].each do |width, height|
        page.current_window.resize_to(width, height)

        visit root_path
        expect(page).to have_css("html[data-theme='nodeva-dark']")
        expect(page).to have_css("main h1", count: 1)
        expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be(true)
        expect(page).to have_link("Start a project", href: "mailto:info@techdrive.co.nz?subject=New%20project", minimum: 1)
      end

      page.current_window.resize_to(1400, 1000)
      visit root_path
      links = all("nav[aria-label=Primary] a").map { [ it.text, URI(it[:href]).fragment ] }
      expect(links.map(&:first)).to eq([ "How we work", "Services", "Client portal", "Contact" ])
      links.each { |_label, fragment| expect(page).to have_css("main ##{fragment}") }

      within("nav[aria-label=Primary]") { click_link "Client portal" }
      expect(page.evaluate_script("document.activeElement.id")).to eq("portal")
      expect(page).to have_current_path(root_path)
    end
  end
end
