require "prawn/table"

# A proposal as an A4 PDF (docs/integrations.md §5), drawn only from a
# ProposalSnapshot hash, never from the proposal itself, so a stored snapshot
# renders the same document again. Everything from the snapshot is drawn as
# literal text: never pass `inline_format: true`, or a description such as
# `<link href=...>` would become markup. A snapshot without a number is a
# draft and says so in its heading and on every page.
class ProposalPdf
  include Prawn::View
  include MoneyHelper

  FONT_DIRECTORY = Rails.root.join("vendor/fonts")
  MARGIN = 48
  BOTTOM_MARGIN = 64
  FOOTER_TOP = -24
  TEXT_SIZE = 10
  SMALL_SIZE = 8.5
  TABLE_SIZE = 9.5
  CELL_PADDING = 6
  SECTION_MINIMUM = 90
  TEXT_COLOR = "1C1E21"
  MUTED_COLOR = "5E636B"
  RULE_COLOR = "D5D8DD"
  HEADER_FILL = "F1F2F4"
  DRAFT_HEADING = "Draft proposal".freeze
  DRAFT_FOOTER = "Draft, not issued".freeze
  NO_BREAK_SPACE = " ".freeze

  def initialize(snapshot)
    @snapshot = snapshot
  end

  def document
    @document ||= Prawn::Document.new(page_size: "A4", margin: [ MARGIN, MARGIN, BOTTOM_MARGIN, MARGIN ],
                                      info: { Title: snapshot.fetch("title"), Creator: snapshot.dig("agency", "name") })
  end

  def render
    @render ||= begin
      draw
      document.render
    end
  end

  private
    attr_reader :snapshot

    def draw
      register_fonts
      font "Geist", size: TEXT_SIZE
      fill_color TEXT_COLOR
      default_leading 2

      draw_header
      draw_title
      draw_recipient
      draw_project
      draw_commercial_terms
      draw_line_items
      draw_totals
      draw_milestones
      draw_text_section("Terms and conditions", snapshot["terms_and_conditions"])
      draw_footer
    end

    def register_fonts
      font_families.update(
        "Geist" => { normal: FONT_DIRECTORY.join("Geist-Regular.ttf").to_s, bold: FONT_DIRECTORY.join("Geist-Bold.ttf").to_s },
        "Bricolage Grotesque" => { bold: FONT_DIRECTORY.join("BricolageGrotesque-Bold.ttf").to_s }
      )
    end

    def draft? = snapshot["number"].nil?

    def draw_header
      agency = snapshot.fetch("agency")
      top = cursor
      left_width = bounds.width * 0.6

      bounding_box([ 0, top ], width: left_width) do
        heading_font(17) { text agency.fetch("name") }
        contact = [ agency["email"], agency["phone"] ].compact.join("  ·  ")
        muted_text(contact) if contact.present?
        muted_text(agency["address"]) if agency["address"]
      end
      left_bottom = cursor

      bounding_box([ left_width, top ], width: bounds.width - left_width) do
        heading_font(13) { text(draft? ? DRAFT_HEADING : "Proposal #{snapshot["number"]}", align: :right) }
      end

      move_cursor_to [ left_bottom, cursor ].min
      move_down 14
      stroke_color RULE_COLOR
      stroke_horizontal_rule
      move_down 22
    end

    def draw_title
      heading_font(21) { text snapshot.fetch("title") }
    end

    def draw_recipient
      recipient = snapshot.fetch("recipient")
      client = snapshot.fetch("client")

      move_down 14
      label_text "Prepared for"
      font("Geist", style: :bold) { text recipient.fetch("name") }
      text client["name"] if client["name"]
      client.fetch("address_lines").each { text it }
      text client["country"] if client["country"]
      text recipient.fetch("email")
    end

    def draw_project
      parts = { "Scope" => snapshot["scope"], "Deliverables" => snapshot["deliverables"], "Timeline" => snapshot["timeline"] }.compact
      return if parts.empty?

      section("Project") do
        parts.each_with_index do |(label, body), index|
          move_down 6 unless index.zero?
          label_text label
          text body
        end
      end
    end

    def draw_commercial_terms
      section("Commercial terms") do
        labelled "Billing model", snapshot.fetch("billing_model").humanize
        labelled "Currency", currency
        labelled "Expiry date", long_date(snapshot["expires_on"]) if snapshot["expires_on"]
        if snapshot["payment_terms"]
          move_down 6
          label_text "Payment terms"
          text snapshot["payment_terms"]
        end
      end
    end

    def draw_line_items
      items = snapshot.fetch("items")

      section("Line items") do
        if items.empty?
          muted_text "No line items yet."
        else
          rows = items.map do |item|
            # One line, as in the preview's table, so a crafted line break can't make a row taller than a page.
            [ item.fetch("description").squish, quantity(item.fetch("quantity")),
              money(item.fetch("unit_amount_cents"), currency), money(item.fetch("amount_cents"), currency) ]
          end
          draw_table([ "Description", "Quantity", "Unit amount", "Amount" ], rows, right_aligned: 1..3)
        end
      end
    end

    def draw_totals
      rows = [ [ "Subtotal", money(snapshot.fetch("subtotal_cents"), currency) ],
               [ tax_line, money(snapshot.fetch("tax_cents"), currency) ],
               [ "Total", money(snapshot.fetch("total_cents"), currency) ] ]
      amount_width = fitted_width(rows.map(&:last), style: :bold)

      totals = make_table(rows, position: :right, column_widths: [ [ bounds.width * 0.5 - amount_width, 120 ].max, amount_width ],
                                cell_style: { size: TABLE_SIZE, padding: [ 4, CELL_PADDING ], borders: [] }) do |grid|
        grid.columns(1).align = :right
        grid.row(2).font_style = :bold
        grid.row(2).borders = [ :top ]
        grid.row(2).border_color = RULE_COLOR
        grid.row(2).padding = [ 6, CELL_PADDING, 4, CELL_PADDING ]
      end

      move_down 10
      # The three totals stay together on one page.
      start_new_page if cursor < totals.height
      totals.draw
    end

    def draw_milestones
      milestones = snapshot.fetch("milestones")
      return if milestones.empty?

      percentage = snapshot["milestone_split"] == "percentage"
      headers = [ "Milestone", "Due date", ("Percentage" if percentage), "Amount" ].compact
      rows = milestones.map do |milestone|
        [ milestone.fetch("title").squish, milestone["due_on"] ? long_date(milestone["due_on"]) : "Not set",
          ("#{Proposal.format_basis_points(milestone.fetch("percentage_bps"))}%" if percentage),
          money(milestone.fetch("amount_cents"), currency) ].compact
      end
      descriptions = milestones.map { it["description"] }

      section("Milestones") do
        draw_table(headers, rows, right_aligned: (headers.size - (percentage ? 2 : 1))...headers.size, notes: descriptions)
      end
    end

    def draw_text_section(title, body)
      return unless body

      section(title) { text body }
    end

    # A table whose header row repeats on every page. The right-aligned
    # columns are as wide as their widest value, so an amount never wraps,
    # and the first column takes the rest. A note is drawn in muted rows under
    # its row, spanning every column, one row per line: prawn-table never
    # splits a row across pages, so a long note in one row would be cut off.
    def draw_table(headers, rows, right_aligned:, notes: [])
      widths = right_aligned.to_h do |column|
        [ column, fitted_width([ headers[column], *rows.map { it[column] } ], style: :bold) ]
      end
      widths[1] ||= fitted_width([ headers[1], *rows.map { it[1] } ], style: :bold)
      # Set outright: prawn-table leaves a table narrower than its width when a row spans columns.
      widths[0] = bounds.width - widths.values.sum

      align = ->(column) { right_aligned.include?(column) ? :right : :left }
      # Padding is set on each cell: a `cell_style` padding would override the note rows' own.
      data = [ headers.each_with_index.map do |header, column|
        { content: header, font_style: :bold, background_color: HEADER_FILL, borders: [], align: align.(column), padding: CELL_PADDING }
      end ]
      rows.each_with_index do |row, index|
        note = notes[index]
        data << row.each_with_index.map do |value, column|
          { content: value, align: align.(column), padding: CELL_PADDING, borders: note ? [] : [ :bottom ] }
        end
        next unless note

        lines = note.split(/\r\n|\r|\n/)
        lines.each_with_index do |line, number|
          last = number == lines.size - 1
          # A blank line keeps its height with a no-break space.
          data << [ { content: line.presence || NO_BREAK_SPACE, colspan: headers.size, size: SMALL_SIZE, text_color: MUTED_COLOR,
                      padding: [ 0, CELL_PADDING, (last ? CELL_PADDING : 0), CELL_PADDING ], borders: last ? [ :bottom ] : [] } ]
        end
      end

      table(data, header: true, width: bounds.width, column_widths: widths,
                  cell_style: { size: TABLE_SIZE, border_color: RULE_COLOR })
    end

    # number_pages draws on every page once the content is laid out; it also
    # takes text with no placeholders, which stamps the draft label.
    def draw_footer
      footer = { width: bounds.width / 2, size: SMALL_SIZE, color: MUTED_COLOR }
      number_pages DRAFT_FOOTER, at: [ 0, FOOTER_TOP ], **footer if draft?
      number_pages "Page <page> of <total>", at: [ bounds.width / 2, FOOTER_TOP ], align: :right, **footer
    end

    # A heading too near the bottom of a page moves to the next one with its content.
    def section(title)
      start_new_page if cursor < SECTION_MINIMUM
      move_down 20
      heading_font(13) { text title }
      move_down 6
      yield
    end

    def heading_font(size, &) = font("Bricolage Grotesque", style: :bold, size: size, &)

    def label_text(label)
      font("Geist", style: :bold, size: SMALL_SIZE) { text label, color: MUTED_COLOR }
      move_down 2
    end

    def muted_text(body) = text(body, size: SMALL_SIZE + 0.5, color: MUTED_COLOR)

    def labelled(label, value)
      formatted_text [ { text: "#{label}  ", styles: [ :bold ] }, { text: value } ]
    end

    def fitted_width(values, style: :normal)
      values.map { width_of(it, size: TABLE_SIZE, style: style) }.max + CELL_PADDING * 2 + 1
    end

    def currency = snapshot.fetch("currency")

    def tax_line
      bps = snapshot["tax_rate_bps"]
      bps ? "#{snapshot["tax_label"]} (#{Proposal.format_basis_points(bps)}%)" : "No tax"
    end

    def quantity(decimal)
      ActiveSupport::NumberHelper.number_to_rounded(BigDecimal(decimal), precision: 2, strip_insignificant_zeros: true)
    end

    def long_date(iso_date) = I18n.l(Date.iso8601(iso_date), format: :long)
end
