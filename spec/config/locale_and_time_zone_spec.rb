require "rails_helper"

RSpec.describe "Locale and time zone" do
  it "uses New Zealand time while storing UTC" do
    expect(Time.zone.tzinfo.identifier).to eq("Pacific/Auckland")
    expect(ActiveRecord.default_timezone).to eq(:utc)
  end

  it "defaults to en-NZ with day-first dates" do
    date = Date.new(2026, 10, 5)

    expect(I18n.default_locale).to eq(:"en-NZ")
    expect(I18n.l(date)).to eq("05/10/2026")
    expect(I18n.l(date, format: :long)).to eq("5 October 2026")
  end

  it "falls back to en for strings en-NZ does not define" do
    expect(I18n.t("errors.messages.blank")).to eq("can't be blank")
  end
end
