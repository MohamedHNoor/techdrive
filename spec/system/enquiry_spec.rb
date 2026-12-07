require "rails_helper"

# The enquiry journey (P2-20), with axe on every page the visitor sees.
RSpec.describe "Enquiry", type: :system do
  include ActiveJob::TestHelper

  it "takes a visitor from the home page through the form's errors to the thank-you page, stores the lead and emails about it" do
    create(:service, name: "Business websites", status: "published")
    SiteSetting.instance.update!(contact_email: "info@techdrive.dev")

    visit root_path
    expect(page).to have_css("main h1", text: "Software built to keep you moving.")
    expect_wcag_clean

    within("header") { click_link "Start a project" }
    expect(page).to have_current_path(contact_path)
    expect(page).to have_css("h1", text: "Start a project")
    expect_wcag_clean

    click_button "Send enquiry"
    expect(page).to have_css("[role=alert]", text: "There is a problem with this form")
    expect(page).to have_link("Name can't be blank", href: "#lead_contact_name")
    expect(page.evaluate_script("document.activeElement.getAttribute('role')")).to eq("alert")
    expect_wcag_clean

    fill_in "Your name", with: "Jordan Lee"
    fill_in "Email", with: "Jordan@Example.test"
    fill_in "Company (optional)", with: "Harbour & Co."
    click_button "Choose a country"
    fill_in "Search countries", with: "zeal"
    expect(page).to have_css("[role=option]", count: 1, text: "New Zealand")
    find("[role=option]", text: "New Zealand").click
    expect(page).to have_button("New Zealand")
    select "Business websites", from: "What do you need?"
    select "In 1 to 3 months", from: "When would you like to start?"
    fill_in "Tell us about your project", with: "A booking system for our three clinics."
    check "I agree to #{SiteSetting.current.agency_name} storing these details so it can reply to my enquiry."
    travel 5.seconds
    click_button "Send enquiry"

    expect(page).to have_css("h1", text: "Thanks, your enquiry is in.")
    expect(page).to have_current_path(contact_thanks_path)
    expect_wcag_clean
    expect(Lead.sole).to have_attributes(contact_name: "Jordan Lee", email: "jordan@example.test", country: "NZ",
                                         service_label: "Business websites", timeline: "1_3_months", source: "website",
                                         stage: "new", consent_version: Lead::CONSENT_VERSION)

    perform_enqueued_jobs
    sign_in_through_browser(world.admin)
    click_link "Email log"
    expect(page).to have_css("h1", text: "Email log")
    within("ul[aria-label='Emails']") do
      expect(page).to have_css("li", count: 2)
      expect(page).to have_css("li", text: /Enquiry acknowledgement.*Sent.*jordan@example\.test/m)
      expect(page).to have_css("li", text: /New enquiry notification.*Sent.*admin@example\.test/m)
    end
    expect_wcag_clean
  end

  it "searches the country list from the keyboard, matching the start of a word first" do
    visit contact_path
    country = find_button("Choose a country")
    expect(country["aria-expanded"]).to eq("false")
    expect(page).to have_no_select("lead[country]", visible: true)

    country.send_keys(:down)
    expect(country["aria-expanded"]).to eq("true")
    expect(page.evaluate_script("document.activeElement.getAttribute('aria-label')")).to eq("Search countries")

    find_field("Search countries").send_keys("united")
    expect(all("[role=option]").first(3).map(&:text)).to eq([ "United Arab Emirates", "United Kingdom", "United States" ])
    expect(page).to have_css("[role=status]", text: /\A\d+ results\z/, visible: :all)

    find_field("Search countries").send_keys(:down, :enter)
    expect(page).to have_button("United Kingdom")
    expect(page.evaluate_script("document.activeElement.id")).to eq("lead_country")
    expect(find("select[name='lead[country]']", visible: :hidden).value).to eq("GB")

    find_button("United Kingdom").send_keys(:down)
    find_field("Search countries").send_keys("narnia")
    expect(page).to have_text("No country matches")
    find_field("Search countries").send_keys(:escape)
    expect(page).to have_no_field("Search countries")
    expect(page).to have_button("United Kingdom", focused: true)

    # axe last: it finishes its run in a blank tab, and leaving the page
    # closes the list, as it closes a native select.
    find_button("United Kingdom").send_keys(:down)
    find_field("Search countries").send_keys("zeal")
    expect(page).to have_css("[role=option]", count: 1, text: "New Zealand")
    expect_wcag_clean
  end
end
