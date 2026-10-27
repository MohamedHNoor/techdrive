require "rails_helper"

RSpec.describe "Media library", type: :system do
  before { sign_in_through_browser(world.staff_content) }
  after { page.current_window.resize_to(1400, 1400) }

  def no_horizontal_scroll? = page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

  [ [ "a phone", 375, 812 ], [ "a desktop", 1400, 1000 ] ].each do |device, width, height|
    it "uploads an image and shows it in the grid on #{device}" do
      page.current_window.resize_to(width, height)
      visit admin_media_assets_path
      expect(page).to have_text("No images yet")

      click_link "Upload image", match: :first
      fill_in "Title", with: "Team at work"
      attach_file "Image", Rails.root.join("spec/fixtures/files/pixel.png")
      fill_in "Alt text", with: "Two people at a whiteboard"
      click_button "Upload image"

      expect(page).to have_text("Image uploaded.")
      within("ul[aria-label=Images]") do
        expect(page).to have_css("img[alt='Two people at a whiteboard']")
        expect(page).to have_text("Team at work")
        expect(page).to have_text("by Cleo Content")
      end
      expect(page.evaluate_script("document.querySelector('ul[aria-label=Images] img').naturalWidth")).to eq(1)
      expect(no_horizontal_scroll?).to be(true)
    end
  end

  it "asks before deleting an image" do
    create(:media_asset, title: "Old banner")
    visit admin_media_assets_path

    click_button "Delete Old banner"
    within("dialog[open]") { click_button "Confirm" }

    expect(page).to have_text("Image deleted.")
    expect(page).to have_text("No images yet")
  end
end
