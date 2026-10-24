require "rails_helper"

RSpec.describe "Smoke", type: :system do
  it "shows the home page in a browser" do
    visit root_path

    expect(page).to have_css("h1")
  end
end
