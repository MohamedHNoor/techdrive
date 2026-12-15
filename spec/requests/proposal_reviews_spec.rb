require "rails_helper"

# The recipient's review page behind the signed link (OD-06, feature 22b).
RSpec.describe "Proposal reviews", type: :request do
  let(:unavailable) { "This proposal link is invalid or has expired. If you still need to review the proposal, contact TechDrive." }

  let(:organization) do
    create(:client_organization, name: "Harbour Clinic Ltd", address_line1: "12 Ponsonby Road", city: "Auckland", postal_code: "1011")
  end
  let(:proposal) do
    create(:proposal, :for_organization, :issued, client_organization: organization, title: "Clinic booking system",
                                                  recipient_name: "Aroha Ngata", recipient_email: "aroha@example.test",
                                                  scope: "Online booking\nfor two clinics", payment_terms: "14 days from invoice",
                                                  terms_and_conditions: "Work starts on acceptance.", expires_on: Date.new(2027, 1, 14),
                                                  tax_rate_percent: "15", tax_label: "GST",
                                                  items: [ { description: "Design", quantity: "1.5", unit_amount: "1000.00" } ],
                                                  milestones: [ { title: "Deposit", percentage: "40" },
                                                                { title: "Launch", description: "Go live", percentage: "60",
                                                                  due_on: Date.new(2027, 3, 1) } ])
  end
  let(:token) { proposal.generate_token_for(:review) }

  before { travel_to Time.zone.local(2026, 12, 15, 10) }

  it "shows the issued terms without a sign-in, and marks the proposal viewed with one audit entry" do
    expect { get proposal_review_path(token) }.to change(AuditLog.where(action: "proposal.viewed"), :count).by(1)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(proposal.number, "Clinic booking system", "from TechDrive", "Aroha Ngata", "aroha@example.test",
                                     "Harbour Clinic Ltd", "12 Ponsonby Road", "Auckland 1011", "New Zealand",
                                     "Online booking\nfor two clinics", "Fixed price", "14 January 2027", "14 days from invoice",
                                     "Design", "NZD 1,500.00", "GST (15%)", "NZD 225.00", "NZD 1,725.00",
                                     "Deposit", "40%", "NZD 690.00", "Launch", "Go live", "1 March 2027", "Not set",
                                     "Work starts on acceptance.")
    expect(response.body).to include('<meta name="robots" content="noindex, nofollow">')
    expect(proposal.reload).to have_attributes(status: "viewed", first_viewed_at: Time.current)
  end

  it "shows each line's quantity without trailing zeros" do
    lines = create(:proposal, :issued, items: [ { description: "Hosting", quantity: "2", unit_amount: "50.00" },
                                                { description: "Support", quantity: "1.25", unit_amount: "80.00" } ])

    get proposal_review_path(lines.generate_token_for(:review))

    rows = Nokogiri::HTML(response.body).css("table").first.css("tbody tr")
    expect(rows.map { [ it.at("th").text.squish, it.css("td").first.text.squish ] }).to eq([ [ "Hosting", "2" ], [ "Support", "1.25" ] ])
  end

  it "serves HTML only, so a JSON request for a good link shows the page" do
    expect { get "#{proposal_review_path(token)}.json" }.to change(AuditLog.where(action: "proposal.viewed"), :count).by(1)

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/html")
    expect(response.body).to include("Clinic booking system")
  end

  it "writes no second audit entry on a later visit" do
    get proposal_review_path(token)

    expect { get proposal_review_path(token) }.not_to change(AuditLog, :count)
    expect(response).to have_http_status(:ok)
  end

  it "renders the snapshot, not the live record" do
    proposal.update_columns(title: "Changed later", recipient_name: "Someone Else", scope: "Changed scope")

    get proposal_review_path(token)

    expect(response.body).to include("Clinic booking system", "Aroha Ngata", "Online booking")
    expect(response.body).not_to include("Changed later", "Someone Else", "Changed scope")
  end

  it "escapes crafted snapshot text" do
    proposal.update_columns(snapshot: proposal.snapshot.merge("title" => "<b>Bold</b>", "terms_and_conditions" => "<script>x()</script>"))

    get proposal_review_path(token)

    expect(response.body).to include("&lt;b&gt;Bold&lt;/b&gt;", "&lt;script&gt;x()&lt;/script&gt;")
    expect(response.body).not_to include("<b>Bold</b>", "<script>x()</script>")
  end

  it "leaves out the parts the snapshot has no value for" do
    plain = create(:proposal, :issued, scope: nil, payment_terms: nil, terms_and_conditions: nil)

    get proposal_review_path(plain.generate_token_for(:review))

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("No tax")
    expect(response.body).not_to include("Project</h2>", "Payment terms", "Milestones</h2>", "Terms and conditions", "Questions?")
  end

  it "offers the agency's email and phone when the snapshot has them" do
    SiteSetting.current.update!(contact_email: "hello@techdrive.test", phone: "+64 9 555 0100")

    get proposal_review_path(create(:proposal, :issued).generate_token_for(:review))

    expect(response.body).to include("Questions? Contact TechDrive at", "mailto:hello@techdrive.test", "+64 9 555 0100")
  end

  describe "a link that doesn't work" do
    def expect_unavailable(path)
      expect { get path }.not_to change(AuditLog, :count)

      expect(response).to have_http_status(:not_found)
      expect(response.body).to include("This link isn't available", unavailable, '<meta name="robots" content="noindex, nofollow">')
      expect(response.body).not_to include("Clinic booking system")
    end

    it "gets the same 404 page for a tampered or garbage token, and changes nothing" do
      expect_unavailable(proposal_review_path("#{token}x"))
      expect_unavailable(proposal_review_path("not-a-token"))
      expect(proposal.reload).to have_attributes(status: "sent", first_viewed_at: nil)
    end

    it "gets it for a bad link asked for as JSON, by suffix or by Accept header" do
      expect_unavailable("#{proposal_review_path("not-a-token")}.json")
      expect(response.media_type).to eq("text/html")

      get proposal_review_path("not-a-token"), headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:not_found)
      expect(response.body).to include(unavailable)
    end

    it "gets it for a draft's token" do
      expect_unavailable(proposal_review_path(create(:proposal).generate_token_for(:review)))
    end

    it "gets it once the link is more than 30 days old" do
      token
      travel 31.days

      expect_unavailable(proposal_review_path(token))
      expect(proposal.reload.status).to eq("sent")
    end

    it "gets it the day after the expiry date" do
      token
      travel_to Time.zone.local(2027, 1, 15, 0, 1)

      expect_unavailable(proposal_review_path(token))
    end
  end
end
