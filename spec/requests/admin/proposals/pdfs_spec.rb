require "rails_helper"

RSpec.describe "Admin proposal PDFs", type: :request do
  def expect_draft_pdf(filename:, title:)
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/pdf")
    expect(response.headers["Content-Disposition"]).to start_with("attachment;").and include(%(filename="#{filename}"))
    expect(response.body).to start_with("%PDF")
    expect(pdf_text(response.body).squish).to include(title, "Draft proposal")
  end

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      before { sign_in_as(world.public_send(person)) }

      it "downloads a lead's draft as a PDF named after its title" do
        proposal = create(:proposal, title: "Clinic booking system", items: [ { description: "Design" } ])

        get admin_proposal_pdf_path(proposal)

        expect_draft_pdf(filename: "clinic-booking-system-draft.pdf", title: "Clinic booking system")
        expect(pdf_text(response.body)).to include("Design")
      end

      it "downloads an organisation's draft" do
        proposal = create(:proposal, :for_organization, title: "Marketing site",
                                                        client_organization: create(:client_organization, name: "Acme Ltd"))

        get admin_proposal_pdf_path(proposal)

        expect_draft_pdf(filename: "marketing-site-draft.pdf", title: "Marketing site")
        expect(pdf_text(response.body)).to include("Acme Ltd")
      end

      it "still downloads a draft whose lead or client is archived" do
        lead_proposal = create(:proposal, title: "Archived lead work")
        lead_proposal.lead.archive!(by: world.admin)
        organization_proposal = create(:proposal, :for_organization, title: "Archived client work")
        organization_proposal.client_organization.archive!

        get admin_proposal_pdf_path(lead_proposal)
        expect_draft_pdf(filename: "archived-lead-work-draft.pdf", title: "Archived lead work")

        get admin_proposal_pdf_path(organization_proposal)
        expect_draft_pdf(filename: "archived-client-work-draft.pdf", title: "Archived client work")
      end

      it "names the file proposal-draft.pdf when the title has no Latin letters or digits" do
        proposal = create(:proposal, title: "提案")

        get admin_proposal_pdf_path(proposal)

        expect_draft_pdf(filename: "proposal-draft.pdf", title: "Draft proposal")
      end

      it "redirects an issued proposal to its stored PDF through a URL that expires after five minutes" do
        proposal = create(:proposal, :issued)
        proposal.pdf.attach(io: StringIO.new("%PDF-stored copy"), filename: "#{proposal.number}.pdf", content_type: "application/pdf",
                            identify: false)

        get admin_proposal_pdf_path(proposal)

        expect(response).to have_http_status(:found)
        location = response.location
        expect(location).to start_with("http://www.example.com/rails/active_storage/disk/")

        get location
        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq("application/pdf")
        expect(response.headers["Content-Disposition"]).to start_with("attachment;").and include(%(filename="#{proposal.number}.pdf"))
        expect(response.body).to eq("%PDF-stored copy")

        travel 6.minutes do
          get location
          expect(response).to have_http_status(:not_found)
        end
      end

      it "renders an issued proposal from its snapshot until the PDF is stored" do
        proposal = create(:proposal, :issued, title: "Clinic booking system")

        get admin_proposal_pdf_path(proposal)

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq("application/pdf")
        expect(response.headers["Content-Disposition"]).to start_with("attachment;").and include(%(filename="#{proposal.number}.pdf"))
        text = pdf_text(response.body).squish
        expect(text).to include(proposal.number, "Clinic booking system")
        expect(text).not_to include("Draft")
        expect(proposal.reload.pdf).not_to be_attached
      end

      it "answers 404 for an unknown proposal" do
        get admin_proposal_pdf_path(SecureRandom.uuid)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  it "refuses staff who cannot manage leads with 403, even for an unknown proposal" do
    proposal = create(:proposal, lead: create(:lead, assigned_to: world.staff_sam))
    sign_in_as(world.staff_sam)

    get admin_proposal_pdf_path(proposal)
    expect(response).to have_http_status(:forbidden)

    get admin_proposal_pdf_path(create(:proposal, :issued, lead: create(:lead, assigned_to: world.staff_sam)))
    expect(response).to have_http_status(:forbidden)

    get admin_proposal_pdf_path(SecureRandom.uuid)
    expect(response).to have_http_status(:forbidden)
  end

  it "refuses client users with the 403 page" do
    sign_in_as(create(:user, :client))

    get admin_proposal_pdf_path(create(:proposal))

    expect(response).to have_http_status(:forbidden)
    expect(response.body).to include("You don't have access to this page.")
  end

  it "sends signed-out visitors to sign in" do
    get admin_proposal_pdf_path(create(:proposal))
    expect(response).to redirect_to(login_path)

    get admin_proposal_pdf_path(create(:proposal, :issued))
    expect(response).to redirect_to(login_path)
  end
end
