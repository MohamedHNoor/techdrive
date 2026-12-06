require "rails_helper"

RSpec.describe "Rich text editor", type: :system do
  before do
    sign_in_through_browser(create(:user, :admin))
    # Drop console entries left by earlier examples in the shared browser.
    page.driver.browser.logs.get(:browser)
  end

  def console_errors
    page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
  end

  def hidden_value = find("input[type=hidden][name='sample[story]']", visible: :hidden).value

  # Trix writes the hidden input after the editor renders; this matcher waits.
  def have_stored_html(html) = have_css("input[type=hidden][name='sample[story]'][value*='#{html}']", visible: :hidden)

  # No screen uses the editor now that the content admin is gone, so each example
  # places a form with one on the dashboard.
  def visit_sample_form
    visit admin_root_path
    inject_component(<<~ERB, id: "rich-text-sample")
      <%= form_with scope: :sample, url: "#", authenticity_token: false do |form| %>
        <%= form.rich_textarea :story, label: "Story" %>
      <% end %>
    ERB
  end

  it "loads Trix on demand, makes headings <h2> and offers no file tools, in the dark admin theme" do
    visit_sample_form

    editor = find("trix-editor#sample_story")
    expect(page).to have_css("trix-toolbar .trix-button--icon-bold")
    expect(page).to have_no_css("trix-toolbar .trix-button--icon-attach", visible: :visible)

    editor.click
    find("trix-toolbar .trix-button--icon-heading-1").click
    editor.send_keys("Our process")
    expect(page).to have_css("trix-editor#sample_story h2", text: "Our process")
    expect(page).to have_stored_html("<h2>Our process</h2>")
    expect(hidden_value).not_to include("<h1>")

    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("techdrive-dark")
    expect(console_errors).to be_empty
  end

  it "keeps a stored <h2> as a heading when the editor loads it" do
    visit_sample_form
    find("trix-editor#sample_story")
    page.execute_script(<<~JS)
      document.querySelector("trix-editor#sample_story").editor.loadHTML("<h2>Stored heading</h2><p>Body</p>")
    JS

    expect(page).to have_css("trix-editor#sample_story h2", text: "Stored heading")
    expect(page).to have_stored_html("<h2>Stored heading</h2>")
  end
end
