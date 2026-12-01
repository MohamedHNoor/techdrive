require "rails_helper"

RSpec.describe "Services", type: :system do
  after { page.current_window.resize_to(1400, 1400) }

  def no_horizontal_scroll? = page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

  it "is added and published in the admin, then shown on the public site" do
    sign_in_through_browser(world.staff_content)
    visit admin_services_path
    expect(page).to have_text("No services yet")

    click_link "Add service", match: :first
    fill_in "Name", with: "Business websites"
    fill_in "Summary", with: "Fast, accessible sites that bring in enquiries."
    find("trix-editor#service_description").click.send_keys("We plan, design and build the site with you.")
    attach_file "Image", Rails.root.join("spec/fixtures/files/pixel.png")
    fill_in "Image alt text", with: "A laptop showing a website"
    click_button "Add service"

    expect(page).to have_text("Service added.")
    click_button "Publish Business websites"
    expect(page).to have_text("Published.")

    [ [ 375, 812 ], [ 1400, 1000 ] ].each do |width, height|
      page.current_window.resize_to(width, height)

      visit services_path
      within("ul[aria-label=Services]") do
        find("li").hover if width >= 1024
        expect(page).to have_css("img[alt='A laptop showing a website']")
        expect(page).to have_text("Fast, accessible sites that bring in enquiries.")
      end
      expect(no_horizontal_scroll?).to be(true)

      click_link "Explore service: Business websites"
      expect(page).to have_css("h1", text: "Business websites")
      expect(page).to have_css(".rich-text", text: "We plan, design and build the site with you.")
      expect(page.evaluate_script("document.querySelector('main img').naturalWidth")).to eq(1)
      expect(no_horizontal_scroll?).to be(true)
    end
  end
end
