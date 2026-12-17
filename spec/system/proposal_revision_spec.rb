require "rails_helper"

# Revising an issued proposal (feature 22d): Revise copies it into a new draft,
# staff change it and issue it, and issuing closes the original still open, so
# the recipient has one live link.
RSpec.describe "Proposal revision", type: :system do
  it "revises a viewed proposal, issues the revision and expires the original" do
    original = travel_to(Time.zone.local(2026, 12, 1, 9)) do
      create(:proposal, :viewed, title: "Clinic booking system", expires_on: Date.current + 30)
    end
    sign_in_through_browser(world.admin)

    visit admin_proposal_path(original)
    expect(page).to have_button("Revise")
    expect_wcag_clean

    click_button "Revise"

    expect(page).to have_text("Started a revision of #{original.number}. Change what you need, then issue it.")
    expect(page).to have_field("Title", with: "Clinic booking system")
    expect_wcag_clean
    fill_in "Title", with: "Clinic booking system, phase one"
    click_button "Save draft"

    revision = Proposal.find_by!(revision_of: original)
    expect(page).to have_text("Revision of #{original.number}")
    expect_wcag_clean

    click_link "Issue proposal"
    expect(page).to have_text("This revision replaces #{original.number}, which expires, and the review link sent for it stops working.")
    expect_wcag_clean
    click_button "Issue and email"

    expect(page).to have_text("#{original.number} is now expired.")
    expect_wcag_clean
    number = revision.reload.number
    click_link original.number

    expect(page).to have_css(".badge", text: "Expired")
    expect(page).to have_text("#{original.number} · Issued 1 December 2026")
    expect(page).to have_text("Expired #{I18n.l(Date.current, format: :long)}")
    expect(page).to have_text("Revised as #{number}")
    expect(page).to have_link("Open revision", href: admin_proposal_path(revision))
    expect(page).to have_no_button("Revise")
    expect_wcag_clean
  end
end
