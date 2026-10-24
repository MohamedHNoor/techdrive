# Default form builder (docs/design-system.md §7, §9): every field gets a
# visible label, an optional hint and inline errors, linked to the control with
# aria-describedby. Builder-only options (label:, hint:, toggle:) never reach
# the Rails helpers.
class NodevaFormBuilder < ActionView::Helpers::FormBuilder
  TEXT_FIELDS = %i[ text_field email_field password_field telephone_field url_field number_field date_field ].freeze

  TEXT_FIELDS.each do |helper|
    define_method(helper) do |attribute, options = {}|
      field(attribute, options, base: "input") { |html_options| super(attribute, html_options) }
    end
  end

  def text_area(attribute, options = {})
    field(attribute, options, base: "textarea") { |html_options| super(attribute, html_options) }
  end

  # Keeps Rails' signature: label: and hint: go in options, classes on html_options.
  def select(attribute, choices = nil, options = {}, html_options = {}, &block)
    options = options.dup
    builder_options = options.extract!(:label, :hint)
    field(attribute, html_options.merge(builder_options), base: "select") do |control_options|
      super(attribute, choices, options, control_options, &block)
    end
  end

  def check_box(attribute, options = {}, checked_value = "1", unchecked_value = "0")
    options = options.dup
    base = options.delete(:toggle) ? "toggle" : "checkbox"
    field(attribute, options, base: base, inline: true) do |html_options|
      super(attribute, html_options, checked_value, unchecked_value)
    end
  end

  # Alert listing every error, linked to its field; focused by Turbo on render
  # through autofocus. Renders nothing when the object is valid.
  def error_summary
    return unless object.respond_to?(:errors) && object.errors.any?

    items = object.errors.map do |error|
      [ error.full_message, (error.attribute == :base ? nil : "##{field_id(error.attribute)}") ]
    end
    @template.render "components/error_summary", items: items
  end

  private
    def field(attribute, options, base:, inline: false)
      options = options.dup
      label = options.delete(:label) || default_label(attribute)
      hint = options.delete(:hint)
      id = options[:id] || field_id(attribute)
      errors = error_messages(attribute)

      described_by = [ ("#{id}_hint" if hint), ("#{id}_error" if errors.any?) ].compact
      control = yield control_options(options, base: base, inline: inline, errors: errors, described_by: described_by)

      @template.render "components/field", label: label, field_id: id, control: control,
                                           hint: hint, errors: errors, inline: inline
    end

    # Adds the daisyUI classes and ARIA attributes, keeping any the caller passed.
    def control_options(options, base:, inline:, errors:, described_by:)
      aria = (options.delete(:aria) || {}).to_h.symbolize_keys
      described_by = [ aria.delete(:describedby), options.delete(:"aria-describedby"), options.delete("aria-describedby"),
                       *described_by ].compact
      aria[:describedby] = described_by.join(" ") if described_by.any?
      aria[:invalid] = true if errors.any?

      options[:aria] = aria if aria.any?
      options[:class] = @template.token_list(base, ("#{base}-error" if errors.any?), ("w-full" unless inline), options[:class])
      options
    end

    def default_label(attribute)
      if object.class.respond_to?(:human_attribute_name)
        object.class.human_attribute_name(attribute)
      else
        attribute.to_s.humanize
      end
    end

    def error_messages(attribute)
      object.respond_to?(:errors) ? object.errors.full_messages_for(attribute) : []
    end
end
