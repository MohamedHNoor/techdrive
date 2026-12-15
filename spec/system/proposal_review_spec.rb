require "rails_helper"

# The recipient's side of an issued proposal (feature 22b): the review link in
# the issued email opens the proposal without a sign-in, and a link that
# doesn't work gets the unavailable page. axe checks both.
RSpec.describe "Proposal review", type: :system do
  include ActiveJob::TestHelper

  it "opens the issued proposal from the email link, then refuses a tampered link" do
    proposal = create(:proposal, title: "Clinic booking system", recipient_name: "Aroha Ngata", expires_on: Date.current + 14,
                                 items: [ { description: "Design", quantity: "2", unit_amount: "500.00" } ],
                                 milestones: [ { title: "Deposit", percentage: "50" }, { title: "Launch", percentage: "50" } ])
    # The block runs the PDF job and the email it enqueues in turn.
    perform_enqueued_jobs { expect(Crm::ProposalIssuance.new(proposal, actor: world.admin).call).to eq(:issued) }

    link = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{http://\S+/proposal_reviews/\S+}]
    visit URI(link).request_uri

    expect(page).to have_css("h1", text: "Clinic booking system")
    expect(page).to have_text("Proposal #{proposal.reload.number} from TechDrive")
    expect(page).to have_text("Aroha Ngata")
    expect(page).to have_css("table", text: "Design")
    expect(page).to have_css("table", text: "Deposit")
    expect(proposal.reload).to have_attributes(status: "viewed", first_viewed_at: be_present)
    expect_wcag_clean

    visit "#{URI(link).request_uri}x"

    expect(page).to have_css("h1", text: "This link isn't available")
    expect(page).to have_no_text("Clinic booking system")
    expect_wcag_clean
  end
end
