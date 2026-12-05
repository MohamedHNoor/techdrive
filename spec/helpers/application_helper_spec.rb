require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  describe "#contact_mail_to" do
    it "links to the agency's contact email with a subject, or with a block for the content" do
      SiteSetting.instance.update!(contact_email: "info@techdrive.co.nz")

      link = Nokogiri::HTML.fragment(helper.contact_mail_to("Book a call", subject: "Book a call", class: "lp-btn")).at("a")
      expect(link.attributes.transform_values(&:value)).to eq("href" => "mailto:info@techdrive.co.nz?subject=Book%20a%20call", "class" => "lp-btn")
      expect(link.text).to eq("Book a call")

      block_link = Nokogiri::HTML.fragment(helper.contact_mail_to(subject: "New project") { "Start a project" }).at("a")
      expect(block_link["href"]).to eq("mailto:info@techdrive.co.nz?subject=New%20project")
      expect(block_link.text).to eq("Start a project")
    end

    it "renders nothing without a contact email, so no link goes nowhere" do
      expect(helper.contact_mail_to("Book a call")).to be_nil
    end
  end

  describe "#initials" do
    it "takes up to two initials" do
      expect([ helper.initials("Sam Staff"), helper.initials("Ana"), helper.initials("Mary Jane Watson"), helper.initials("") ])
        .to eq([ "SS", "A", "MJ", "" ])
    end
  end

  describe "#account_detail" do
    it "shows a staff member's role and a client's active organisations" do
      staff = create(:user, :admin)
      client = create(:user, :client)
      client.organization_memberships.first.client_organization.update!(name: "Harbour & Co.")
      create(:organization_membership, user: client, deactivated_at: Time.current,
        client_organization: create(:client_organization, name: "Former Client Ltd"))

      expect(helper.account_detail(staff)).to eq("Administrator")
      expect(helper.account_detail(client)).to eq("Harbour & Co.")
    end
  end

  describe "#greeting" do
    it "follows the time of day" do
      times = [ 6, 12, 16, 17, 23 ].map { Time.zone.local(2026, 12, 5, it) }

      expect(times.map { helper.greeting(it) }).to eq(%w[ Morning Afternoon Afternoon Evening Evening ])
    end
  end
end
