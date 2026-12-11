require "rails_helper"

RSpec.describe NotificationsHelper, type: :helper do
  let(:lead) { create(:lead) }

  def display(event, params) = helper.notification_display(build(:notification, event: event, notifiable: lead, params: params))

  it "shows a new enquiry with the service as a second line when there is one" do
    expect(display("enquiry.received", { "contact_name" => "Priya Patel", "service_label" => "Business websites" }))
      .to eq(icon: "inbox", text: "New enquiry from Priya Patel", detail: "Business websites", path: admin_lead_path(lead))
    expect(display("enquiry.received", { "contact_name" => "Priya Patel", "service_label" => nil })).to include(detail: nil)
    expect(display("enquiry.received", { "contact_name" => "Priya Patel", "service_label" => "" })).to include(detail: nil)
  end

  it "names who assigned the lead" do
    expect(display("lead.assigned", { "contact_name" => "Priya Patel", "actor_name" => "Avery Admin" }))
      .to eq(icon: "users", text: "Avery Admin assigned you Priya Patel", detail: nil, path: admin_lead_path(lead))
  end

  it "fails loudly for an event without a display" do
    expect { display("invoice.issued", {}) }.to raise_error(KeyError, /invoice\.issued/)
  end
end
