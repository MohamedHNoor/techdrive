# Development and test only (see config/routes.rb): every component with sample
# data, for checking in both themes. Administrators only.
class Admin::StyleguidesController < Admin::BaseController
  # In-memory sample for the Forms section; nothing is stored.
  class SampleForm
    include ActiveModel::Model
    include ActiveModel::Attributes

    PLANS = [ [ "Starter", "starter" ], [ "Growth", "growth" ] ].freeze

    attribute :name, :string
    attribute :email, :string
    attribute :password, :string
    attribute :plan, :string
    attribute :notes, :string
    attribute :story, :string
    attribute :terms, :boolean, default: false
    attribute :updates, :boolean, default: false

    validates :name, presence: true
    validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
    validates :plan, inclusion: { in: PLANS.map(&:last) }
    validates :terms, acceptance: { accept: true }

    def self.model_name = ActiveModel::Name.new(self, nil, "Sample")
  end

  def show
    authorize [ :admin, :styleguide ]
    @sample = SampleForm.new

    case params[:demo]
    when "toasts"
      flash.now[:notice] = "Sample notice: your changes are saved."
      flash.now[:alert] = "Sample alert: something went wrong."
    when "confirmed"
      flash.now[:notice] = "Action confirmed."
    end
  end

  def update
    authorize [ :admin, :styleguide ]
    @sample = SampleForm.new(params.expect(sample: %i[ name email password plan notes story terms updates ]))

    if @sample.valid?
      redirect_to admin_styleguide_path(anchor: "forms"), notice: "Sample form is valid.", status: :see_other
    else
      render :show, status: :unprocessable_content
    end
  end
end
