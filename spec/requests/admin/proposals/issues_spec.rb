require "rails_helper"

RSpec.describe "Admin proposal issues", type: :request do
  def html = Nokogiri::HTML(response.body)
  def problems = html.css("main [role=alert] li").map { it.text.squish }
  def issue_button = html.at("main form[action='#{admin_proposal_issue_path(@proposal)}'] button")

  def issuable(**attributes)
    @proposal = create(:proposal, expires_on: Date.current + 30, items: [ { description: "Design", quantity: "1", unit_amount: "1000" } ],
                                  **attributes)
  end

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "confirms what issuing does, then issues, emails the PDF and moves the lead on" do
        lead = create(:lead, stage: "qualified")
        issuable(lead:, title: "Clinic booking system", recipient_name: "Aroha Ngata", recipient_email: "aroha@example.test",
                 tax_rate_percent: "15", tax_label: "GST")

        get new_admin_proposal_issue_path(@proposal)

        expect(response).to have_http_status(:ok)
        expect(html.at("main h1").text.squish).to eq("Issue Clinic booking system")
        text = html.at("main").text.squish
        expect(text).to include("emails it as a PDF to Aroha Ngata (aroha@example.test)", "You can't edit it afterwards.",
                                "The lead moves to Proposal sent.", "NZD 1,150.00", I18n.l(Date.current + 30, format: :long))
        expect(html.at("main [role=alert]")).to be_nil
        expect(issue_button.text.squish).to eq("Issue and email")

        expect { post admin_proposal_issue_path(@proposal) }.to have_enqueued_job(GenerateDocumentPdfJob).with(@proposal)

        number = "PRO-#{Time.current.year}-0001"
        expect(response).to redirect_to(admin_proposal_path(@proposal))
        expect(response).to have_http_status(:see_other)
        expect(flash[:notice]).to eq("Issued #{number}. The PDF will be emailed to aroha@example.test.")
        expect(@proposal.reload).to have_attributes(status: "sent", number: number)
        expect(AuditLog.where(action: "proposal.issued").sole.actor).to eq(user)
        expect(lead.reload.stage).to eq("proposal_sent")
      end

      it "issues an organisation's proposal without mentioning a lead" do
        issuable(lead: nil, client_organization: create(:client_organization))

        get new_admin_proposal_issue_path(@proposal)
        expect(html.text).not_to include("The lead moves")

        post admin_proposal_issue_path(@proposal)
        expect(@proposal.reload).to be_sent
      end

      it "says nothing about the stage for a lead past Qualified" do
        issuable(lead: create(:lead, stage: "negotiation"))

        get new_admin_proposal_issue_path(@proposal)

        expect(html.text).not_to include("The lead moves")
      end

      it "lists every problem with a link to edit the draft, offers no Issue button, and refuses the issue" do
        @proposal = create(:proposal, expires_on: nil)

        get new_admin_proposal_issue_path(@proposal)

        expect(response).to have_http_status(:ok)
        expect(problems).to eq([ Proposal::NEEDS_EXPIRY, Proposal::NEEDS_LINE ])
        expect(html.at("main [role=alert] a[href='#{edit_admin_proposal_path(@proposal)}']").text).to eq("Edit draft")
        expect(issue_button).to be_nil
        expect(html.at("main dl").text.squish).to include("Not given")

        expect { post admin_proposal_issue_path(@proposal) }.not_to have_enqueued_job(GenerateDocumentPdfJob)

        expect(response).to have_http_status(:unprocessable_content)
        expect(problems).to eq([ Proposal::NEEDS_EXPIRY, Proposal::NEEDS_LINE ])
        expect(issue_button).to be_nil
        expect(@proposal.reload).to be_draft
        expect(DocumentSequence.count).to eq(0)
      end

      it "refuses a past expiry date" do
        issuable(expires_on: Date.current - 1)

        post admin_proposal_issue_path(@proposal)

        expect(response).to have_http_status(:unprocessable_content)
        expect(problems).to eq([ Proposal::EXPIRY_PASSED ])
      end

      it "refuses a draft whose lead is archived, without an Edit link" do
        issuable
        @proposal.lead.archive!(by: world.admin)

        get new_admin_proposal_issue_path(@proposal)

        expect(problems).to eq([ Proposal::RESTORE_LEAD ])
        expect(html.at("main [role=alert] a")).to be_nil
        expect(issue_button).to be_nil
      end

      it "sends an issued proposal back to its preview, changing nothing" do
        issued = create(:proposal, :issued)
        message = "This proposal has already been issued as #{issued.number}."

        get new_admin_proposal_issue_path(issued)
        expect(response).to redirect_to(admin_proposal_path(issued))
        expect(flash[:alert]).to eq(message)

        expect { post admin_proposal_issue_path(issued) }.not_to have_enqueued_job(GenerateDocumentPdfJob)
        expect(response).to redirect_to(admin_proposal_path(issued))
        expect(flash[:alert]).to eq(message)
        expect(AuditLog.where(action: "proposal.issued")).to be_empty
      end

      it "sends a draft issued by someone else meanwhile back to its preview, queuing nothing (F-52)" do
        issuable
        allow_any_instance_of(Proposal).to receive(:with_lock).and_wrap_original do |original, *args, &block|
          Proposal.where(id: @proposal.id).update_all(status: "sent", number: "PRO-2026-9999", issued_at: Time.current, snapshot: {},
                                                      snapshot_digest: "a" * 64)
          original.call(*args, &block)
        end

        expect { post admin_proposal_issue_path(@proposal) }.not_to have_enqueued_job(GenerateDocumentPdfJob)

        expect(response).to redirect_to(admin_proposal_path(@proposal))
        expect(response).to have_http_status(:see_other)
        expect(flash[:alert]).to eq("This proposal has already been issued as PRO-2026-9999.")
        expect(AuditLog.where(action: "proposal.issued")).to be_empty
        expect(DocumentSequence.count).to eq(0)
      end

      it "shows names and titles as text" do
        issuable(title: "<b>Bold</b>", recipient_name: "<i>Aroha</i>")

        get new_admin_proposal_issue_path(@proposal)

        expect(response.body).not_to include("<b>Bold</b>", "<i>Aroha</i>")
        expect(html.at("main h1").text).to eq("Issue <b>Bold</b>")
      end

      it "answers 404 for an unknown proposal" do
        get new_admin_proposal_issue_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)

        post admin_proposal_issue_path(SecureRandom.uuid)
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  describe "a revision" do
    before { sign_in_as(world.admin) }

    def revision_of(original) = issuable(lead: original.lead, revision_of: original)

    it "says the open original expires, then issues the revision and expires it" do
      original = create(:proposal, :viewed)
      revision_of(original)

      get new_admin_proposal_issue_path(@proposal)

      expect(html.at("main").text.squish)
        .to include("This revision replaces #{original.number}, which expires, and the review link sent for it stops working.")
      expect(issue_button).to be_present

      post admin_proposal_issue_path(@proposal)

      expect(response).to redirect_to(admin_proposal_path(@proposal))
      expect(flash[:notice]).to eq("Issued #{@proposal.reload.number}. The PDF will be emailed to #{@proposal.recipient_email}. " \
                                   "#{original.number} is now expired.")
      expect(original.reload).to be_expired
    end

    it "says nothing about an original already rejected" do
      original = create(:proposal, :rejected)
      revision_of(original)

      get new_admin_proposal_issue_path(@proposal)
      expect(html.text).not_to include("This revision replaces")

      post admin_proposal_issue_path(@proposal)
      expect(flash[:notice]).not_to include("now expired")
      expect(original.reload).to be_rejected
    end

    it "lists an accepted original as the problem, and refuses the issue" do
      original = create(:proposal, :accepted)
      revision_of(original)
      message = "The original proposal #{original.number} has been accepted, so this revision can't be issued."

      get new_admin_proposal_issue_path(@proposal)

      expect(problems).to eq([ message ])
      expect(issue_button).to be_nil

      post admin_proposal_issue_path(@proposal)

      expect(response).to have_http_status(:unprocessable_content)
      expect(problems).to eq([ message ])
      expect(@proposal.reload).to be_draft
    end
  end

  it "refuses staff who cannot manage leads with 403, even for an unknown proposal" do
    issuable(lead: create(:lead, assigned_to: world.staff_sam))
    sign_in_as(world.staff_sam)

    get new_admin_proposal_issue_path(@proposal)
    expect(response).to have_http_status(:forbidden)
    post admin_proposal_issue_path(@proposal)
    expect(response).to have_http_status(:forbidden)
    post admin_proposal_issue_path(SecureRandom.uuid)
    expect(response).to have_http_status(:forbidden)

    expect(@proposal.reload).to be_draft
  end

  it "refuses client users with the 403 page" do
    sign_in_as(create(:user, :client))

    post admin_proposal_issue_path(issuable)

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("You don't have access to this page.")
    expect(@proposal.reload).to be_draft
  end

  it "sends signed-out visitors to sign in" do
    post admin_proposal_issue_path(issuable)

    expect(response).to redirect_to(login_path)
    expect(@proposal.reload).to be_draft
  end
end
