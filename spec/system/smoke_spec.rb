require "rails_helper"

RSpec.describe "Smoke", type: :system do
  it "shows the home page in a browser" do
    visit root_path

    expect(page).to have_css("h1")
  end

  it "runs the importmap scripts under the Content Security Policy" do
    visit root_path

    expect(page.evaluate_script("typeof window.Turbo")).to eq("object")
  end
end
