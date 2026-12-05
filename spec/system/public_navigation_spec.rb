require "rails_helper"

RSpec.describe "Public page navigation", type: :system do
  before do
    page.current_window.resize_to(1400, 1400)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "no-preference" } ])
    create(:page, slug: "privacy", title: "Privacy Policy", status: "published")
    create(:navigation_link, label: "Privacy", url: "/privacy", status: "published")
  end

  after do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end

  def observe_transitions
    page.execute_script(<<~JS)
      window.pageTransitionCount = 0;
      const startTransition = document.startViewTransition.bind(document);
      document.startViewTransition = (...args) => {
        window.pageTransitionCount += 1;
        return startTransition(...args);
      };
    JS
  end

  it "uses a short native transition while keeping menu destinations as separate pages" do
    visit root_path
    observe_transitions

    expect(page.evaluate_script("getComputedStyle(document.documentElement, '::view-transition-new(root)').animationDuration")).to eq("0.22s")
    within("nav[aria-label=Primary]") { click_link "Privacy" }

    expect(page).to have_current_path("/privacy")
    expect(page).to have_css("h1", text: "Privacy Policy")
    expect(page.evaluate_script("window.pageTransitionCount")).to be >= 1
  end

  it "keeps navigation instant when reduced motion is requested" do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    visit root_path
    observe_transitions

    within("nav[aria-label=Primary]") { click_link "Privacy" }

    expect(page).to have_current_path("/privacy")
    expect(page).to have_css("h1", text: "Privacy Policy")
    expect(page.evaluate_script("window.pageTransitionCount")).to eq(0)
  end

  it "still navigates when the browser does not support view transitions" do
    visit root_path
    page.execute_script("document.startViewTransition = undefined")

    within("nav[aria-label=Primary]") { click_link "Privacy" }

    expect(page).to have_current_path("/privacy")
    expect(page).to have_css("h1", text: "Privacy Policy")
  end
end
