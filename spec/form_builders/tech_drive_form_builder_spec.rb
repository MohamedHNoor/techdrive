require "rails_helper"

RSpec.describe TechDriveFormBuilder, type: :helper do
  let(:sample_class) do
    Class.new do
      include ActiveModel::Model
      attr_accessor :name, :email, :bio, :plan, :terms, :updates, :story, :photo

      def self.model_name = ActiveModel::Name.new(self, nil, "Sample")
      def self.human_attribute_name(attribute, *) = { "email" => "Email address" }.fetch(attribute.to_s) { super }
    end
  end
  let(:sample) { sample_class.new }

  def form(object = sample, **options, &fields)
    Nokogiri::HTML.fragment(helper.form_with(model: object, url: "/samples", builder: TechDriveFormBuilder, **options, &fields))
  end

  describe "text-style fields" do
    it "labels the control by its id with the model's attribute name" do
      html = form { |f| f.email_field :email }

      input = html.at("input[type=email]")
      expect(input["id"]).to eq("sample_email")
      expect(html.at("label[for='sample_email']").text).to eq("Email address")
      expect(input["class"].split).to include("input", "w-full")
    end

    it "uses a given label and describes the control by its hint" do
      html = form { |f| f.text_field :name, label: "Full name", hint: "As on invoices" }

      expect(html.at("label[for='sample_name']").text).to eq("Full name")
      expect(html.at("#sample_name_hint").text).to eq("As on invoices")
      expect(html.at("#sample_name")["aria-describedby"]).to eq("sample_name_hint")
    end

    it "leaves out aria-describedby and aria-invalid without a hint or errors" do
      input = form { |f| f.text_field :name }.at("#sample_name")

      expect(input["aria-describedby"]).to be_nil
      expect(input["aria-invalid"]).to be_nil
      expect(input["class"]).not_to include("input-error")
    end

    it "marks an invalid control and describes it by its errors" do
      sample.errors.add(:name, :blank)
      sample.errors.add(:name, "is too short")

      html = form { |f| f.text_field :name }
      input = html.at("#sample_name")

      expect(input["aria-invalid"]).to eq("true")
      expect(input["aria-describedby"]).to eq("sample_name_error")
      expect(input["class"].split).to include("input", "input-error")
      expect(html.at("#sample_name_error").inner_html).to eq("Name can't be blank<br>Name is too short")
      expect(html.at(".field_with_errors")).to be_nil
    end

    it "lists the hint before the errors" do
      sample.errors.add(:name, :blank)

      input = form { |f| f.text_field :name, hint: "Hint" }.at("#sample_name")

      expect(input["aria-describedby"]).to eq("sample_name_hint sample_name_error")
    end

    it "passes other options through, adds classes and keeps a caller's describedby" do
      input = form { |f| f.text_field :name, autocomplete: "name", required: true, class: "font-mono",
                                             data: { test: "x" }, aria: { describedby: "extra" }, hint: "Hint" }.at("#sample_name")

      expect(input["autocomplete"]).to eq("name")
      expect(input["required"]).to eq("required")
      expect(input["data-test"]).to eq("x")
      expect(input["class"].split).to include("input", "font-mono")
      expect(input["aria-describedby"]).to eq("extra sample_name_hint")
      expect(input["hint"]).to be_nil
      expect(input["label"]).to be_nil
    end

    it "escapes label, hint and error text" do
      sample.errors.add(:name, "<b>bad</b>")

      html = form { |f| f.text_field :name, label: "<i>Name</i>", hint: "<u>hint</u>" }.to_html

      expect(html).to include("&lt;i&gt;Name&lt;/i&gt;", "&lt;u&gt;hint&lt;/u&gt;", "&lt;b&gt;bad&lt;/b&gt;")
      expect(html).not_to include("<i>", "<u>", "<b>")
    end

    it "renders a textarea with the textarea classes" do
      sample.errors.add(:bio, :blank)

      textarea = form { |f| f.text_area :bio }.at("textarea#sample_bio")

      expect(textarea["class"].split).to include("textarea", "textarea-error", "w-full")
    end

    it "works without an object" do
      html = Nokogiri::HTML.fragment(helper.form_with(url: "/search", builder: TechDriveFormBuilder) { |f| f.text_field :query, hint: "Name or email" })

      expect(html.at("label[for='query']").text).to eq("Query")
      expect(html.at("#query")["aria-describedby"]).to eq("query_hint")
      expect(html.at("#query")["aria-invalid"]).to be_nil
    end
  end

  describe "#password_field" do
    it "renders a plain password input by default" do
      html = form { |f| f.password_field :name }

      expect(html.at("input#sample_name")["type"]).to eq("password")
      expect(html.at("[data-controller]")).to be_nil
    end

    it "adds a hidden show-password button tied to the field when revealable" do
      html = form { |f| f.password_field :name, label: "Password", revealable: true, data: { action: "input->x#y" } }

      wrapper = html.at(".password-field[data-controller='password-visibility']")
      input = wrapper.at("input#sample_name")
      button = wrapper.at("button.password-toggle")
      expect(input.attributes.slice("type", "data-password-visibility-target", "data-action").transform_values(&:value))
        .to eq("type" => "password", "data-password-visibility-target" => "input", "data-action" => "input->x#y")
      expect(input["revealable"]).to be_nil
      expect(button.attributes.slice("type", "aria-pressed", "aria-controls").transform_values(&:value))
        .to eq("type" => "button", "aria-pressed" => "false", "aria-controls" => "sample_name")
      expect(button.key?("hidden")).to be(true)
      expect(button.at(".sr-only").text).to eq("Show password")
      expect(html.at("label[for='sample_name']").text).to eq("Password")
    end
  end

  describe "#select" do
    it "renders the choices with a label, hint and error wiring" do
      sample.errors.add(:plan, :inclusion)

      html = form { |f| f.select :plan, [ [ "Starter", "starter" ], [ "Growth", "growth" ] ], { include_blank: "Choose a plan", hint: "Change later" } }
      select = html.at("select#sample_plan")

      expect(html.at("label[for='sample_plan']").text).to eq("Plan")
      expect(select.css("option").map(&:text)).to eq([ "Choose a plan", "Starter", "Growth" ])
      expect(select["class"].split).to include("select", "select-error", "w-full")
      expect(select["aria-describedby"]).to eq("sample_plan_hint sample_plan_error")
      expect(select["hint"]).to be_nil
    end
  end

  describe "#check_box" do
    it "renders the inline layout and keeps the hidden field" do
      html = form { |f| f.check_box :terms, label: "I accept the terms" }

      expect(html.at("input[type=hidden][name='sample[terms]']")["value"]).to eq("0")
      checkbox = html.at("input[type=checkbox]#sample_terms")
      expect(checkbox["class"].split).to include("checkbox")
      expect(checkbox["class"]).not_to include("w-full")
      expect(html.at("label[for='sample_terms']").text).to eq("I accept the terms")
    end

    it "uses the toggle style without leaking the option" do
      sample.errors.add(:updates, :blank)

      toggle = form { |f| f.check_box :updates, toggle: true, hint: "Monthly at most" }.at("input[type=checkbox]")

      expect(toggle["class"].split).to include("toggle", "toggle-error")
      expect(toggle["class"]).not_to include("checkbox")
      expect(toggle["toggle"]).to be_nil
      expect(toggle["aria-describedby"]).to eq("sample_updates_hint sample_updates_error")
    end
  end

  describe "#error_summary" do
    it "renders nothing for a valid object" do
      expect(form { |f| f.error_summary }.at("[role=alert]")).to be_nil
    end

    it "lists every message, linking attribute errors to their fields" do
      sample.errors.add(:name, :blank)
      sample.errors.add(:email, "<b>is odd</b>")
      sample.errors.add(:base, "Something else went wrong")

      html = form do |f|
        f.error_summary + f.text_field(:name) + f.email_field(:email)
      end
      summary = html.at("[role=alert]")

      expect(summary["tabindex"]).to eq("-1")
      expect(summary.key?("autofocus")).to be(true)
      expect(summary.text).to include("There is a problem with this form")
      expect(summary.css("li").map(&:text)).to eq([ "Name can't be blank", "Email address <b>is odd</b>", "Something else went wrong" ])
      links = summary.css("li a").map { |a| a["href"] }
      expect(links).to eq([ "#sample_name", "#sample_email" ])
      links.each { |href| expect(html.at(href)).to be_present }
      # Plain fragment links: a Turbo visit would re-render the page and drop the errors.
      expect(summary.css("li a").map { |a| a["data-turbo"] }).to all(eq("false"))
      expect(summary.to_html).not_to include("<b>")
    end
  end

  describe "rich text area" do
    it "labels the editor, describes it by its hint and loads Trix through the rich-text controller" do
      html = form { |f| f.rich_text_area :story, label: "Project story", hint: "Headings and lists" }
      editor = html.at("trix-editor")

      expect(editor["id"]).to eq("sample_story")
      expect(html.at("label[for='sample_story']").text).to eq("Project story")
      expect(editor["aria-describedby"]).to eq("sample_story_hint")
      expect(editor["class"].split).to include("trix-content", "rich-text-editor", "w-full")
      expect(editor["data-controller"]).to eq("rich-text")
      expect(editor["data-action"]).to include("trix-file-accept->rich-text#refuseFile", "trix-attachment-add->rich-text#removeAttachment")
      expect(html.at("input[type=hidden][name='sample[story]']")["id"]).to eq(editor["input"])
    end

    it "marks an invalid editor and describes it by its errors" do
      sample.errors.add(:story, :blank)
      editor = form { |f| f.rich_textarea :story }.at("trix-editor")

      expect(editor["aria-invalid"]).to eq("true")
      expect(editor["aria-describedby"]).to eq("sample_story_error")
      expect(editor["class"].split).to include("rich-text-editor-error")
    end
  end

  describe "file field" do
    it "labels the input and keeps the accept list" do
      html = form { |f| f.file_field :photo, accept: "image/png", hint: "PNG only" }
      input = html.at("input[type=file]")

      expect(html.at("label[for='sample_photo']")).to be_present
      expect(input["accept"]).to eq("image/png")
      expect(input["aria-describedby"]).to eq("sample_photo_hint")
      expect(input["class"].split).to include("file-input", "w-full")
    end
  end
end
