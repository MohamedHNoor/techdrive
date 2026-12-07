require "axe-rspec"

# Accessibility checks for system specs: `expect_wcag_clean` runs axe-core on
# the whole rendered page against WCAG 2.0, 2.1 and 2.2, levels A and AA.
# axe-core has no WCAG 2.2 level A tag: the 2.2 rules it can automate are AA.
module AxeHelpers
  WCAG_TAGS = %i[ wcag2a wcag2aa wcag21a wcag21aa wcag22aa ].freeze

  # Turbo marks <html aria-busy> while it renders a visit, so wait for the
  # page to settle before axe reads it.
  def expect_wcag_clean
    expect(page).to have_no_css("html[aria-busy]")
    expect(page).to be_axe_clean.according_to(*WCAG_TAGS)
  end
end

RSpec.configure do |config|
  config.include AxeHelpers, type: :system
end
