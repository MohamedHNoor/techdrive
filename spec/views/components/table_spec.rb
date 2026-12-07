require "rails_helper"

RSpec.describe "components/_table", type: :view do
  def html = Nokogiri::HTML.fragment(rendered)

  let(:row) { Data.define(:name, :city) }
  let(:columns) do
    [ { label: "Name", primary: true, cell: ->(row) { link_to row.name, "/rows/#{row.name.parameterize}" } },
      { label: "City", cell: ->(row) { row.city } } ]
  end
  let(:rows) { [ row.new("Acme Ltd", "Auckland"), row.new("Globex Inc", "Wellington") ] }

  it "renders a captioned table with column headers and each row headed by its primary cell" do
    render "components/table", caption: "Clients", rows: rows, columns: columns

    table = html.at("div.md\\:block > table.table")
    expect(table.at("caption").text).to eq("Clients")
    expect(table.at("caption")["class"]).to eq("sr-only")
    expect(table.css("thead th[scope=col]").map(&:text)).to eq([ "Name", "City" ])
    expect(table.css("tbody tr").map { it.css("th[scope=row], td").map { |cell| cell.text.strip } })
      .to eq([ [ "Acme Ltd", "Auckland" ], [ "Globex Inc", "Wellington" ] ])
    expect(table.at("tbody th[scope=row] a")["href"]).to eq("/rows/acme-ltd")
    expect(html.at("div.md\\:block")["class"]).to include("hidden")
  end

  it "renders the same rows as cards below md, the primary cell as the title and the rest as label and value pairs" do
    render "components/table", caption: "Clients", rows: rows, columns: columns

    list = html.at("ul[aria-label='Clients']")
    expect(list["class"]).to include("md:hidden")
    cards = list.css("> li")
    expect(cards.map { it.at("div.font-semibold a").text }).to eq([ "Acme Ltd", "Globex Inc" ])
    expect(cards.first.css("dl > div").map { [ it.at("dt").text, it.at("dd").text ] }).to eq([ [ "City", "Auckland" ] ])
  end

  it "escapes text cells" do
    render "components/table", caption: "Clients", rows: [ row.new("x", "<script>alert(1)</script>") ], columns: columns

    expect(rendered).not_to include("<script>alert(1)</script>")
    expect(rendered).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
    expect(html.css("script")).to be_empty
  end

  it "needs exactly one primary column" do
    expect { render "components/table", caption: "x", rows: rows, columns: [ { label: "Name", cell: ->(row) { row.name } } ] }
      .to raise_error(ActionView::Template::Error, /exactly one primary column/)
    two = columns.map { it.merge(primary: true) }
    expect { render "components/table", caption: "x", rows: rows, columns: two }
      .to raise_error(ActionView::Template::Error, /exactly one primary column/)
  end
end
