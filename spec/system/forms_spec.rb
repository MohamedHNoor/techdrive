require "rails_helper"

RSpec.describe "Forms", type: :system do
  # The styleguide is for administrators only.
  before { sign_in_through_browser(create(:user, :admin)) }

  def focused_id
    page.evaluate_script("document.activeElement.id")
  end

  def focused_role
    page.evaluate_script("document.activeElement.getAttribute('role')")
  end

  it "moves focus to the error summary after a failed submit and links each error to its field" do
    visit admin_styleguide_path(anchor: "forms")

    click_button "Submit sample"

    expect(page).to have_css("[role=alert][autofocus]", text: "There is a problem with this form")
    Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until focused_role == "alert" }
    expect(focused_role).to eq("alert")

    within("[role=alert][autofocus]") { click_link "Email can't be blank" }

    expect(focused_id).to eq("sample_email")
    # Chrome logs the intended 422 response as a failed resource; anything else is a real error.
    errors = page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }
    expect(errors.map(&:message).reject { |message| message.include?("status of 422") }).to be_empty
  end
end
