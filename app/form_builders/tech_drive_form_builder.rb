# Default form builder (docs/design-system.md §7, §9): every field gets a
# visible label, an optional hint and inline errors, linked to the control with
# aria-describedby. Builder-only options (label:, hint:, toggle:, revealable:)
# never reach the Rails helpers.
class TechDriveFormBuilder < ActionView::Helpers::FormBuilder
  TEXT_FIELDS = %i[ text_field email_field telephone_field url_field number_field date_field datetime_field ].freeze

  TEXT_FIELDS.each do |helper|
    define_method(helper) do |attribute, options = {}|
      field(attribute, options, base: "input") { |html_options| super(attribute, html_options) }
    end
  end

  # With revealable: true, a button inside the field shows or hides the password.
  def password_field(attribute, options = {})
    options = options.dup
    revealable = options.delete(:revealable)
    id = options[:id] || field_id(attribute)
    if revealable
      data = (options.delete(:data) || {}).to_h.symbolize_keys
      options[:data] = data.merge("password-visibility-target": "input")
    end

    field(attribute, options, base: "input") do |html_options|
      control = super(attribute, html_options)
      revealable ? @template.render("components/password_reveal", control: control, field_id: id) : control
    end
  end

  def text_area(attribute, options = {})
    field(attribute, options, base: "textarea") { |html_options| super(attribute, html_options) }
  end

  # Trix editor (ADR-026): the label targets the editor, which takes its
  # accessible name from it; the rich-text controller loads Trix on demand.
  def rich_textarea(attribute, options = {})
    options = options.dup
    data = (options.delete(:data) || {}).to_h.symbolize_keys
    data[:controller] = [ data[:controller], "rich-text" ].compact.join(" ")
    data[:action] = [ data[:action], "trix-file-accept->rich-text#refuseFile trix-attachment-add->rich-text#removeAttachment" ].compact.join(" ")
    options[:class] = @template.token_list("trix-content", options[:class])
    field(attribute, options.merge(data: data), base: "rich-text-editor") { |html_options| super(attribute, html_options) }
  end
  alias_method :rich_text_area, :rich_textarea

  def file_field(attribute, options = {})
    field(attribute, options, base: "file-input") { |html_options| super(attribute, html_options) }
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
