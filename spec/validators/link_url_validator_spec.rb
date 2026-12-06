require "rails_helper"

RSpec.describe LinkUrlValidator do
  it "accepts site paths and https addresses" do
    [ "/", "/services", "/services/web-design?ref=home#top", "https://example.test", "https://www.linkedin.com/company/techdrive" ]
      .each { expect(described_class.valid?(it)).to be(true), it }
  end

  it "refuses everything else" do
    [ "//evil.test", "http://example.test", "javascript:alert(1)", "JAVASCRIPT:alert(1)", "mailto:a@example.test",
      "data:text/html,hi", "services", "https://", "/a b", "/\\evil.test", " /services\n", "/#{"a" * 255}", "ftp://example.test" ]
      .each { expect(described_class.valid?(it)).to be(false), it.inspect }
  end

  it "adds a readable error and skips blanks" do
    link = NavigationLink.new(url: "javascript:alert(1)")
    link.validate

    expect(link.errors[:url]).to include("must be a path like /services or an https:// address")
    expect(PageSection.new(kind: "cta", heading: "x").tap(&:validate).errors[:cta_url]).to be_empty
  end
end
