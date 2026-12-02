require "rails_helper"

RSpec.describe Faq do
  it "requires a question of up to 200 characters and an answer" do
    faq = described_class.new(question: "a" * 201, answer: "")

    expect(faq).not_to be_valid
    expect(faq.errors.attribute_names).to include(:question, :answer)
  end

  it "trims the question and appends new questions last" do
    first = create(:faq, question: "  How long does it take?  ")
    second = create(:faq)

    expect(first.question).to eq("How long does it take?")
    expect([ first.position, second.position ]).to eq([ 1, 2 ])
  end

  it "refuses images in the answer" do
    faq = build(:faq, answer: '<p>See</p><img src="https://example.test/x.png">')

    expect(faq).not_to be_valid
    expect(faq.errors[:answer]).to include("can't contain images; use the media library")
  end

  it "refuses an unknown status at the database" do
    faq = create(:faq)

    expect { faq.update_column(:status, "archived") }.to raise_error(ActiveRecord::StatementInvalid, /faqs_status_check/)
  end
end
