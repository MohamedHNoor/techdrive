require "rails_helper"

# Re-measures WCAG 2.2 AA contrast (4.5:1 for normal text) for every
# colour/content pair in the daisyUI theme (docs/design-system.md §3, §4).
RSpec.describe "Theme contrast" do
  css = Rails.root.join("app/assets/tailwind/application.css").read
  themes = css.scan(/@plugin "\.\/daisyui-theme\.mjs" \{(.*?)\}/m).flatten.to_h do |block|
    name = block[/name: "([^"]+)"/, 1]
    colors = block.scan(/--color-([a-z0-9-]+):\s*(#\h{6})/).to_h
    [ name, colors ]
  end

  def self.luminance(hex)
    hex.delete("#").scan(/../).map { |c| c.to_i(16) / 255.0 }
      .map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
      .zip([ 0.2126, 0.7152, 0.0722 ]).sum { |c, w| c * w }
  end

  def self.contrast(a, b)
    hi, lo = [ luminance(a), luminance(b) ].sort.reverse
    (hi + 0.05) / (lo + 0.05)
  end

  it "defines the dark theme and the portal's light theme" do
    expect(themes.keys).to contain_exactly("techdrive-dark", "techdrive-portal")
  end

  themes.each do |name, colors|
    pairs = (colors.keys.grep(/-content\z/) - [ "base-content" ]).map { |content| [ content.delete_suffix("-content"), content ] }
    pairs += %w[ base-100 base-200 base-300 ].map { |base| [ base, "base-content" ] }

    pairs.each do |background, foreground|
      it "#{name}: #{foreground} on #{background} is at least 4.5:1" do
        ratio = self.class.contrast(colors.fetch(background), colors.fetch(foreground))

        expect(ratio).to be >= 4.5
      end
    end
  end
end
