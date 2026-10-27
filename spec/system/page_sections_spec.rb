require "rails_helper"

RSpec.describe "Page sections", type: :system do
  let(:page_record) { create(:page, title: "Process") }

  before do
    create(:page_section, page: page_record, heading: "Introduction")
    sign_in_through_browser(world.staff_content)
  end

  after { page.current_window.resize_to(1400, 1400) }

  def no_horizontal_scroll? = page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

  [ [ "a phone", 375, 812 ], [ "a desktop", 1400, 1000 ] ].each do |device, width, height|
    it "adds a process steps section with two items and moves it up on #{device}" do
      page.current_window.resize_to(width, height)
      visit edit_admin_page_path(page_record)

      click_link "Process steps"
      fill_in "Heading", with: "How we work"
      fill_in "Item 1 title", with: "Discover"
      fill_in "Item 1 description", with: "We learn your goals."
      fill_in "Item 2 title", with: "Build"
      expect(no_horizontal_scroll?).to be(true)
      click_button "Add section"

      expect(page).to have_text("Section added.")
      within("ol[aria-label='Sections in page order']") do
        expect(page).to have_css("li:last-child", text: "How we work")
        click_button "Move Process steps section 2 up"
      end

      within("ol[aria-label='Sections in page order']") do
        expect(page).to have_css("li:first-child", text: "How we work")
      end
      expect(PageSection.find_by!(heading: "How we work").items.map { it["title"] }).to eq(%w[ Discover Build ])
      expect(no_horizontal_scroll?).to be(true)
    end
  end
end
