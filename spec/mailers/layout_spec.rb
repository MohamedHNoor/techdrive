require "rails_helper"

RSpec.describe "Mailer layout" do
  before do
    stub_const("LayoutProbeMailer", Class.new(ApplicationMailer) do
      def probe
        mail(to: "client@example.test", subject: "Layout probe") do |format|
          format.text { render plain: "Hello from the probe.", layout: "mailer" }
          format.html { render html: "<p>Hello from the probe.</p>".html_safe, layout: "mailer" }
        end
      end
    end)
  end

  let(:mail) { LayoutProbeMailer.probe }

  it "wraps HTML in the branded 600px table with inline styles only" do
    html = mail.html_part.body.to_s

    expect(html).to include("Nodeva Digital")
    expect(html).to include("max-width: 600px")
    expect(html).to include("<p>Hello from the probe.</p>")
    expect(html).to include("Digital products. Built to perform.")
    expect(html).not_to include("<script")
    expect(html).not_to include('class="')
  end

  it "ends the text part with the footer" do
    text = mail.text_part.body.to_s

    expect(text).to start_with("Hello from the probe.")
    expect(text.strip).to end_with("Nodeva Digital · Digital products. Built to perform.")
  end
end
