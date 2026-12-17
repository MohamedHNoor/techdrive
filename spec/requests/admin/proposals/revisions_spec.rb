require "rails_helper"

RSpec.describe "Admin proposal revisions", type: :request do
  def revisions_of(proposal) = Proposal.where(revision_of: proposal)

  [ :admin, :staff_leads ].each do |person|
    context "as #{person}" do
      let(:user) { world.public_send(person) }

      before { sign_in_as(user) }

      it "copies a sent, viewed, rejected or expired proposal into a new draft and opens it for editing" do
        %i[ issued viewed rejected expired ].each do |state|
          original = create(:proposal, state)

          post admin_proposal_revision_path(original)

          revision = revisions_of(original).sole
          expect(response).to redirect_to(edit_admin_proposal_path(revision))
          expect(response).to have_http_status(:see_other)
          expect(flash[:notice]).to eq("Started a revision of #{original.number}. Change what you need, then issue it.")
          expect(revision).to have_attributes(status: "draft", created_by: user, title: original.title)
        end
        expect(AuditLog.where(action: "proposal.revised").pluck(:actor_id).uniq).to eq([ user.id ])
      end

      it "sends a second Revise to the revision already made" do
        original = create(:proposal, :rejected)
        post admin_proposal_revision_path(original)
        revision = revisions_of(original).sole

        post admin_proposal_revision_path(original)

        expect(response).to redirect_to(admin_proposal_path(revision))
        expect(response).to have_http_status(:see_other)
        expect(flash[:notice]).to eq("#{original.number} already has a revision.")
        expect(revisions_of(original).count).to eq(1)
      end

      it "refuses a draft or an accepted proposal, writing nothing" do
        { create(:proposal) => "Drafts are edited directly, not revised.",
          create(:proposal, :accepted) => "An accepted proposal can't be revised." }.each do |original, alert|
          expect { post admin_proposal_revision_path(original) }.not_to change(Proposal, :count)

          expect(response).to redirect_to(admin_proposal_path(original))
          expect(response).to have_http_status(:see_other)
          expect(flash[:alert]).to eq(alert)
        end
        expect(AuditLog.where(action: "proposal.revised")).to be_empty
      end

      it "refuses while the lead is archived, with the restore message" do
        original = create(:proposal, :expired).tap { it.lead.archive!(by: world.admin) }

        expect { post admin_proposal_revision_path(original) }.not_to change(Proposal, :count)

        expect(response).to redirect_to(admin_proposal_path(original))
        expect(flash[:alert]).to eq(Proposal::RESTORE_LEAD)
      end

      it "answers 404 for an unknown proposal" do
        post admin_proposal_revision_path(SecureRandom.uuid)

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  it "refuses staff who cannot manage leads with 403, even for an unknown proposal" do
    original = create(:proposal, :rejected, lead: create(:lead, assigned_to: world.staff_sam))
    sign_in_as(world.staff_sam)

    post admin_proposal_revision_path(original)
    expect(response).to have_http_status(:forbidden)
    post admin_proposal_revision_path(SecureRandom.uuid)
    expect(response).to have_http_status(:forbidden)

    expect(revisions_of(original)).to be_empty
  end

  it "refuses client users with the 403 page" do
    original = create(:proposal, :rejected)
    sign_in_as(create(:user, :client))

    post admin_proposal_revision_path(original)

    expect(response).to have_http_status(:forbidden)
    expect(revisions_of(original)).to be_empty
  end

  it "sends signed-out visitors to sign in" do
    original = create(:proposal, :rejected)

    post admin_proposal_revision_path(original)

    expect(response).to redirect_to(login_path)
    expect(revisions_of(original)).to be_empty
  end
end
