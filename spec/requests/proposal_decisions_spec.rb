require "rails_helper"

# The recipient's accept or reject behind the signed link (OD-06 steps 4 to 6, feature 22c).
RSpec.describe "Proposal decisions", type: :request do
  let(:unavailable) { "This proposal link is invalid or has expired. If you still need to review the proposal, contact TechDrive." }
  let(:proposal) do
    create(:proposal, :viewed, title: "Clinic booking system", recipient_name: "Aroha Ngata", recipient_email: "aroha@example.test",
                               expires_on: Date.new(2027, 1, 14))
  end
  let(:token) { proposal.generate_token_for(:review) }

  before { travel_to Time.zone.local(2026, 12, 15, 10) }

  def form(record = proposal, **changes)
    { decision: "accepted", signer_name: "Aroha Ngata", signer_email: "aroha@example.test", terms_accepted: "1",
      snapshot_digest: record.snapshot_digest }.merge(changes)
  end

  def decide(link = token, record = proposal, **changes)
    post proposal_review_decision_path(link), params: { proposal_acceptance: form(record, **changes) }
  end

  def expect_unavailable
    expect(response).to have_http_status(:not_found)
    expect(response.media_type).to eq("text/html")
    expect(response.body).to include(unavailable)
  end

  def decisions = AuditLog.where(action: %w[ proposal.accepted proposal.rejected ])

  it "ends the review page with both forms, filled in with the recipient and carrying the issued digest" do
    get proposal_review_path(token)

    page = Nokogiri::HTML(response.body)
    forms = page.css("form[action='#{proposal_review_decision_path(token)}'][method='post']")
    expect(forms.size).to eq(2)
    expect(forms.map { it.at_css("input[name='proposal_acceptance[decision]']")["value"] }).to eq(%w[ accepted rejected ])
    forms.each do |form|
      expect(form.at_css("input[name='proposal_acceptance[snapshot_digest]']")["value"]).to eq(proposal.snapshot_digest)
      expect(form.at_css("input[name='proposal_acceptance[signer_name]']")["value"]).to eq("Aroha Ngata")
      expect(form.at_css("input[name='proposal_acceptance[signer_email]']")["value"]).to eq("aroha@example.test")
    end
    expect(page.at_css("#accept_proposal_acceptance_terms_accepted")).to be_present
    expect(page.at_css("#reject_proposal_acceptance_reason")).to be_present
    expect(page.at_css("details")["open"]).to be_nil
    expect(response.body).to include("Accept or reject this proposal", "not an electronic signature", "Reject this proposal instead",
                                     "Tell TechDrive why, if you&#39;d like to.")
  end

  it "records an acceptance, then confirms it once" do
    expect { decide }.to change(ProposalAcceptance, :count).by(1).and change(decisions, :count).by(1)

    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(proposal_review_decision_path(token))
    expect(proposal.reload).to have_attributes(status: "accepted", accepted_at: Time.current)
    expect(ProposalAcceptance.sole).to have_attributes(decision: "accepted", signer_name: "Aroha Ngata", user_agent: nil)
    expect(ProposalAcceptance.sole.ip_address.to_s).to eq("127.0.0.1")
    expect(EmailDelivery.sole).to have_attributes(action: "accepted", recipient: "admin@example.test")

    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Proposal accepted", "You accepted proposal", proposal.number, "from TechDrive",
                                     "will be in touch about the next steps", "The link in your email no longer works.")
    expect(response.body).to include('<meta name="robots" content="noindex, nofollow">')
    expect(response.body).not_to include(token)

    get proposal_review_decision_path(token)
    expect_unavailable
  end

  it "records a rejection with its reason, then confirms it" do
    decide(decision: "rejected", terms_accepted: "0", reason: "The budget moved to next year.")

    expect(proposal.reload).to have_attributes(status: "rejected", rejected_at: Time.current)
    expect(ProposalAcceptance.sole).to have_attributes(decision: "rejected", reason: "The budget moved to next year.")
    follow_redirect!
    expect(response.body).to include("Proposal rejected", "You rejected proposal", proposal.number, "TechDrive has been told.")
    expect(response.body).not_to include("next steps")
  end

  it "records the name and email the recipient typed, which may differ from the recipient's" do
    decide(signer_name: "Mere Parata", signer_email: "Mere@Example.test")

    expect(ProposalAcceptance.sole).to have_attributes(signer_name: "Mere Parata", signer_email: "mere@example.test")
  end

  describe "an incomplete form" do
    it "shows the acceptance again with its errors and what was typed, writing nothing and recording no view" do
      sent = create(:proposal, :issued, expires_on: Date.new(2027, 1, 14))

      expect { decide(sent.generate_token_for(:review), sent, signer_name: " ", signer_email: "kept@example.test", terms_accepted: "0") }
        .not_to change(AuditLog, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Full name can&#39;t be blank", "The terms box must be ticked to accept the proposal")
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("#accept_proposal_acceptance_signer_email")["value"]).to eq("kept@example.test")
      expect(page.at_css("#reject_proposal_acceptance_signer_email")["value"]).to eq(sent.recipient_email)
      expect(page.at_css("details")["open"]).to be_nil
      expect(ProposalAcceptance.count).to eq(0)
      expect(sent.reload).to have_attributes(status: "sent", first_viewed_at: nil)
    end

    it "refuses an acceptance whose tick box was left out of the form" do
      post proposal_review_decision_path(token), params: { proposal_acceptance: form.except(:terms_accepted) }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("The terms box must be ticked to accept the proposal")
      expect(ProposalAcceptance.count).to eq(0)
    end

    it "opens the rejection again with its errors and its reason" do
      decide(decision: "rejected", signer_email: "not an email", reason: "Too dear")

      expect(response).to have_http_status(:unprocessable_content)
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("details")["open"]).not_to be_nil
      expect(page.at_css("#reject_proposal_acceptance_reason").text).to include("Too dear")
      expect(response.body).to include("Email address is invalid")
      expect(proposal.reload.status).to eq("viewed")
    end
  end

  describe "a link or decision that can't go ahead" do
    it "gets the 404 page for a bad link, writing nothing" do
      decide("#{token}x")

      expect_unavailable
      expect(ProposalAcceptance.count).to eq(0)
    end

    it "gets the 404 page once the proposal has expired" do
      token
      travel_to Time.zone.local(2027, 1, 15)
      decide

      expect_unavailable
      expect(ProposalAcceptance.count).to eq(0)
    end

    it "gets the 404 page for a tampered digest, writing nothing" do
      decide(snapshot_digest: "b" * 64)

      expect_unavailable
      expect(ProposalAcceptance.count).to eq(0)
      expect(proposal.reload.status).to eq("viewed")
    end

    it "closes the link after a decision: the review page and a second decision get the 404 page" do
      decide

      get proposal_review_path(token)
      expect_unavailable

      expect { decide(decision: "rejected", reason: "Changed my mind") }.not_to change(ProposalAcceptance, :count)
      expect_unavailable
      expect(proposal.reload.status).to eq("accepted")
    end

    it "gets the 404 page for the confirmation without a decision just made" do
      get proposal_review_decision_path(token)

      expect_unavailable
    end
  end

  describe "HTML only" do
    it "answers a bad link asked for as JSON with the 404 page" do
      post proposal_review_decision_path("garbage", format: :json), params: { proposal_acceptance: form }
      expect_unavailable

      post proposal_review_decision_path("garbage"), params: { proposal_acceptance: form }, as: :json
      expect_unavailable
    end

    it "records a good decision asked for as JSON and redirects to the confirmation" do
      post proposal_review_decision_path(token, format: :json), params: { proposal_acceptance: form }

      expect(response).to have_http_status(:see_other)
      expect(ProposalAcceptance.count).to eq(1)
    end
  end

  it "filters the signer's name, email and reason from the logged parameters" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    filtered = filter.filter("proposal_acceptance" => { "signer_name" => "Aroha", "signer_email" => "aroha@example.test",
                                                        "reason" => "Too dear", "decision" => "rejected" })

    expect(filtered["proposal_acceptance"]).to eq("signer_name" => "[FILTERED]", "signer_email" => "[FILTERED]",
                                                  "reason" => "[FILTERED]", "decision" => "rejected")
  end
end
