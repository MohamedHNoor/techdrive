require "rails_helper"

RSpec.describe "UUID primary keys" do
  it "generates tables with UUID primary keys" do
    options = Rails.application.config.generators.options[:active_record]

    expect(options[:primary_key_type]).to eq(:uuid)
  end

  it "orders records by creation time by default" do
    expect(ApplicationRecord.implicit_order_column.to_s).to eq("created_at")
  end
end
