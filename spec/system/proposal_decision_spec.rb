require "rails_helper"

# The recipient's decision on an issued proposal (feature 22c): from the review
# link in the issued email, they accept with the tick box or reject with a
# reason, and see a confirmation. axe checks every page state shown.
RSpec.describe "Proposal decision", type: :system do
  include ActiveJob::TestHelper

  def open_review_link(title:)
    proposal = create(:proposal, title:, recipient_name: "Aroha Ngata", recipient_email: "aroha@example.test",
                                 expires_on: Date.current + 14, items: [ { description: "Design", quantity: "2", unit_amount: "500.00" } ])
    # The block runs the PDF job and the email it enqueues in turn.
    perform_enqueued_jobs { expect(Crm::ProposalIssuance.new(proposal, actor: world.admin).call).to eq(:issued) }

    link = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{http://\S+/proposal_reviews/\S+}]
    visit URI(link).request_uri
    proposal
  end

  it "accepts the proposal once the form is complete, then confirms it" do
    proposal = open_review_link(title: "Clinic booking system")

    expect(page).to have_css("h2", text: "Accept or reject this proposal")
    expect(page).to have_field("Full name", with: "Aroha Ngata")
    expect(page).to have_field("Email address", with: "aroha@example.test")
    expect_wcag_clean

    fill_in "Full name", with: " "
    click_on "Accept proposal"

    expect(page).to have_text("Full name can't be blank")
    expect(page).to have_text("The terms box must be ticked to accept the proposal")
    expect(proposal.reload.status).to eq("viewed")
    expect_wcag_clean

    fill_in "Full name", with: "Aroha Ngata"
    check "I have read this proposal and accept its terms as shown above."
    click_on "Accept proposal"

    expect(page).to have_css("h1", text: "Proposal accepted")
    expect(page).to have_text("You accepted proposal #{proposal.number} from TechDrive.")
    expect(proposal.reload).to have_attributes(status: "accepted", accepted_at: be_present)
    expect(proposal.proposal_acceptance).to have_attributes(signer_name: "Aroha Ngata", signer_email: "aroha@example.test")
    expect_wcag_clean
  end

  it "rejects the proposal with a reason from the section that opens below the acceptance" do
    proposal = open_review_link(title: "Booking app")

    expect(page).to have_no_field("Reason (optional)")
    find("summary", text: "Reject this proposal instead").click
    fill_in "Reason (optional)", with: "The budget moved to next year."
    click_on "Reject proposal"

    expect(page).to have_css("h1", text: "Proposal rejected")
    expect(page).to have_text("You rejected proposal #{proposal.number} from TechDrive. TechDrive has been told.")
    expect(proposal.reload).to have_attributes(status: "rejected", rejected_at: be_present)
    expect(proposal.proposal_acceptance.reason).to eq("The budget moved to next year.")
  end
end
