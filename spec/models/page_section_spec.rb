require "rails_helper"

RSpec.describe PageSection do
  let(:page) { create(:page) }

  def section(kind, **attributes) = described_class.new(page:, kind:, heading: "Heading", **attributes)

  it "knows the field set of every kind in the database check" do
    check = described_class.connection.check_constraints("page_sections").find { it.name == "page_sections_kind_check" }

    expect(check.expression.scan(/'(\w+)'/).flatten).to eq(described_class::KINDS.keys)
  end

  it "accepts each kind with its own fields" do
    image = create(:media_asset)
    full = { subheading: "Sub", cta_label: "Start a Project", cta_url: "/contact", secondary_cta_label: "View Our Work",
             secondary_cta_url: "/portfolio", media_asset: image, body: "<p>Text</p>",
             items: [ { "title" => "Discover", "description" => "We learn your goals." } ] }

    described_class::KINDS.each do |kind, fields|
      attributes = {}
      attributes[:subheading] = full[:subheading] if fields.include?(:subheading)
      attributes.merge!(full.slice(:cta_label, :cta_url)) if fields.include?(:cta)
      attributes.merge!(full.slice(:secondary_cta_label, :secondary_cta_url)) if fields.include?(:secondary_cta)
      attributes[:media_asset] = image if fields.include?(:media_asset)
      attributes[:body] = full[:body] if fields.include?(:body)
      attributes[:items] = full[:items] if fields.include?(:items)

      expect(section(kind, **attributes)).to be_valid, "#{kind}: #{section(kind, **attributes).tap(&:validate).errors.full_messages}"
    end
  end

  it "refuses fields a kind doesn't use" do
    invalid = section("services", subheading: "ok", cta_label: "Go", cta_url: "/go", body: "<p>x</p>",
                      items: [ { "title" => "x", "description" => "" } ], media_asset: create(:media_asset))

    expect(invalid).not_to be_valid
    expect(invalid.errors.attribute_names).to include(:cta_label, :cta_url, :body, :items, :media_asset)
    expect(invalid.errors.attribute_names).not_to include(:subheading)
    expect(section("text", subheading: "x").tap(&:validate).errors[:subheading]).to include("isn't used by this kind of section")
  end

  it "requires a heading except for text sections" do
    expect(section("intro", heading: " ")).not_to be_valid
    expect(section("text", heading: nil, body: "<p>Terms</p>")).to be_valid
  end

  it "refuses an unknown kind, also at the database" do
    expect(section("gallery")).not_to be_valid
    created = create(:page_section, page:)
    expect { created.update_column(:kind, "gallery") }.to raise_error(ActiveRecord::StatementInvalid, /page_sections_kind_check/)
  end

  it "pairs each button label with its link" do
    expect(section("cta", cta_label: "Go").tap(&:validate).errors[:cta_url]).to include("can't be blank when the button has a label")
    expect(section("cta", cta_url: "/go").tap(&:validate).errors[:cta_label]).to include("can't be blank when the button has a link")
    expect(section("cta", cta_label: "Go", cta_url: "javascript:alert(1)").tap(&:validate).errors[:cta_url])
      .to include("must be a path like /services or an https:// address")
  end

  it "limits lengths" do
    invalid = section("hero", heading: "a" * 121, subheading: "a" * 301, cta_label: "a" * 41, cta_url: "/x")

    expect(invalid).not_to be_valid
    expect(invalid.errors.attribute_names).to include(:heading, :subheading, :cta_label)
  end

  describe "items" do
    it "builds items from the form's fixed rows and drops blank rows" do
      record = section("process_steps")
      record.item_rows = { "0" => { "title" => " Discover ", "description" => "Goals" }, "1" => { "title" => "", "description" => " " },
                           "2" => { "title" => "Build", "description" => "" } }

      expect(record.items).to eq([ { "title" => "Discover", "description" => "Goals" }, { "title" => "Build", "description" => "" } ])
      expect(record.item_rows.size).to eq(8)
      expect(record.item_rows.last).to eq({ "title" => "", "description" => "" })
    end

    it "requires a title per item and limits count and lengths" do
      too_many = Array.new(9) { { "title" => "Step", "description" => "" } }
      expect(section("reasons", items: too_many).tap(&:validate).errors[:items]).to include("can't be more than 8")

      record = section("reasons", items: [ { "title" => "", "description" => "x" }, { "title" => "a" * 81, "description" => "a" * 301 } ])
      record.validate
      expect(record.errors[:items]).to include("1 needs a title", "2 title is too long (maximum is 80 characters)",
                                               "2 description is too long (maximum is 300 characters)")
    end

    it "refuses items in another shape" do
      [ [ { "title" => "x" } ], [ { "title" => "x", "description" => "y", "url" => "/z" } ], [ "x" ], { "title" => "x" } ].each do |items|
        expect(section("highlights", items:).tap(&:validate).errors[:items]).to include("are not in the expected format"), items.inspect
      end
    end
  end

  it "refuses deleting an image that a section uses" do
    image = create(:media_asset)
    create(:page_section, page:, kind: "hero", media_asset: image)

    # PostgreSQL up to 18 reports a RESTRICT key as 23503, which Rails raises as
    # InvalidForeignKey; 19 reports 23001, which Rails leaves as StatementInvalid.
    expect { image.delete }.to raise_error(ActiveRecord::StatementInvalid) { |error|
      expect(error.cause).to be_a(PG::ForeignKeyViolation).or be_a(PG::RestrictViolation)
    }
  end

  it "appends within its page" do
    other_page = create(:page)
    first = create(:page_section, page:)
    second = create(:page_section, page:)
    elsewhere = create(:page_section, page: other_page)

    expect([ first.position, second.position, elsewhere.position ]).to eq([ 1, 2, 1 ])
  end
end
