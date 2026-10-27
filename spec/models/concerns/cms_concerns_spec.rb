require "rails_helper"

RSpec.describe "Shared CMS concerns" do
  before(:all) { CmsConcernTables.create! }
  after(:all) { CmsConcernTables.drop! }

  def record(**attributes) = CmsTestRecord.create!({ title: "Brand strategy" }.merge(attributes))

  describe Publishable do
    it "starts as a draft without a published time" do
      item = record

      expect(item).to be_draft
      expect(item.published_at).to be_nil
      expect(CmsTestRecord.drafts).to eq([ item ])
    end

    it "stamps published_at on publish and clears it on unpublish" do
      item = record
      travel_to Time.zone.local(2026, 10, 27, 9, 0) do
        item.publish!
      end

      expect(item.reload).to be_published
      expect(item.published_at).to eq(Time.zone.local(2026, 10, 27, 9, 0))
      expect(CmsTestRecord.published).to eq([ item ])

      item.unpublish!
      expect(item.reload).to be_draft
      expect(item.published_at).to be_nil
    end

    it "keeps the first published time when other fields change" do
      item = record(status: "published")
      stamped = item.published_at

      item.update!(title: "Renamed")
      expect(item.reload.published_at).to eq(stamped)
    end

    it "refuses an unknown status" do
      item = CmsTestRecord.new(title: "x", status: "archived")

      expect(item).not_to be_valid
      expect(item.errors[:status]).to include("is not included in the list")
    end

    it "works on a table without published_at" do
      draft = CmsTestDraft.create!(answer: "Yes")

      draft.publish!
      expect(draft.reload).to be_published
    end
  end

  describe Sluggable do
    it "generates a slug from the source" do
      expect(record(title: "  Web Design & Development! ").slug).to eq("web-design-development")
    end

    it "adds -2, -3 when the generated slug is taken" do
      record(title: "Branding")

      expect(record(title: "Branding").slug).to eq("branding-2")
      expect(record(title: "branding").slug).to eq("branding-3")
    end

    it "cuts long slugs at a hyphen within 100 characters" do
      slug = record(title: ("word " * 30)).slug

      expect(slug.length).to be <= 100
      expect(slug).to end_with("word")
      expect(slug).to match(Sluggable::FORMAT)
    end

    it "keeps the suffix within 100 characters" do
      title = "a" * 120
      record(title: title)

      second = record(title: title).slug
      expect(second.length).to eq(100)
      expect(second).to end_with("-2")
    end

    it "leaves the slug blank when the source has no usable characters" do
      item = CmsTestRecord.new(title: "!!!")

      expect(item).not_to be_valid
      expect(item.errors[:slug]).to include("can't be blank")
    end

    it "normalizes an entered slug" do
      expect(record(slug: "  Our-Work ").slug).to eq("our-work")
    end

    it "refuses an entered duplicate instead of renaming it" do
      record(slug: "about")
      item = CmsTestRecord.new(title: "About us", slug: "about")

      expect(item).not_to be_valid
      expect(item.errors[:slug]).to include("has already been taken")
    end

    it "refuses an entered slug in the wrong format" do
      [ "two--hyphens", "-edge", "under_score", "space here", "a" * 101 ].each do |slug|
        item = CmsTestRecord.new(title: "x", slug: slug)
        expect(item).not_to be_valid, slug
      end
    end

    it "keeps the slug when the source changes" do
      item = record(title: "Old name")

      item.update!(title: "New name")
      expect(item.reload.slug).to eq("old-name")
    end
  end

  describe Positionable do
    let(:group) { SecureRandom.uuid }
    let(:other_group) { SecureRandom.uuid }

    it "appends within each scope" do
      first = record(group_id: group)
      second = record(group_id: group)
      elsewhere = record(group_id: other_group)

      expect([ first, second, elsewhere ].map(&:position)).to eq([ 1, 2, 1 ])
    end

    it "puts a record moved to another scope last there" do
      record(group_id: other_group)
      moving = record(group_id: group)

      moving.update!(group_id: other_group)
      expect(moving.reload.position).to eq(2)
    end

    it "keeps an explicit position" do
      expect(record(group_id: group, position: 7).position).to eq(7)
    end

    it "moves a record higher and lower by swapping with its neighbour" do
      a, b, c = Array.new(3) { record(group_id: group) }
      record(group_id: other_group)

      expect(c.move_higher!).to be(true)
      expect(CmsTestRecord.where(group_id: group).ordered).to eq([ a, c, b ])

      expect(a.reload.move_lower!).to be(true)
      expect(CmsTestRecord.where(group_id: group).ordered).to eq([ c, a, b ])
    end

    it "does nothing at the edges" do
      a, b = Array.new(2) { record(group_id: group) }

      expect(a.move_higher!).to be(false)
      expect(b.move_lower!).to be(false)
      expect([ a.reload.position, b.reload.position ]).to eq([ 1, 2 ])
    end

    it "orders ties by creation time" do
      a = record(group_id: group, position: 1)
      b = travel(1.second) { record(group_id: group, position: 1) }

      expect(CmsTestRecord.where(group_id: group).ordered).to eq([ a, b ])
    end
  end

  describe CmsRichText do
    it "stores rich text without a column on the owning table" do
      item = record(body: "<h2>Scope</h2><p>Hello</p>")

      expect(CmsTestRecord.column_names).not_to include("body")
      expect(item.reload.body.to_plain_text).to include("Scope")
    end

    it "refuses attachments" do
      blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("x"), filename: "a.txt")
      item = CmsTestRecord.new(title: "x", body: %(<p>Hi</p><action-text-attachment sgid="#{blob.attachable_sgid}"></action-text-attachment>))

      expect(item).not_to be_valid
      expect(item.errors[:body]).to include("can't contain files or images")
    end

    it "refuses raw images, which the sanitizer would keep" do
      item = CmsTestRecord.new(title: "x", body: %(<p>Hi</p><img src="https://tracker.example/p.png">))

      expect(item).not_to be_valid
      expect(item.errors[:body]).to include("can't contain images; use the media library")
    end

    it "accepts text, headings, lists, quotes and links" do
      body = %(<h2>Scope</h2><p>Plain <strong>text</strong></p><ul><li>One</li></ul><blockquote>Quote</blockquote><a href="https://example.test">Link</a>)

      expect(CmsTestRecord.new(title: "x", body: body)).to be_valid
    end

    it "validates presence when required" do
      draft = CmsTestDraft.new

      expect(draft).not_to be_valid
      expect(draft.errors[:answer]).to include("can't be blank")
    end

    # Validation refuses the <img>; rendering must still be safe for anything stored.
    it "sanitizes hostile markup when rendered" do
      item = CmsTestRecord.new(title: "x", body: <<~HTML)
        <h2 style="color:red" onclick="alert(1)">Heading</h2>
        <script>alert("x")</script>
        <img src="x" onerror="alert(1)">
        <a href="javascript:alert(1)">bad link</a>
        <a href="https://example.test/ok">good link</a>
        <iframe src="https://evil.test"></iframe>
      HTML
      html = item.body.to_s

      expect(html).not_to include("<script", "onerror", "onclick", "javascript:", "<iframe", "style=")
      expect(html).to include("<h2>Heading</h2>", %(href="https://example.test/ok"))
    end
  end
end
