# The enquiry form at /contact (PRD §4.5): each enquiry is stored as a lead.
# Spam is filtered without a CAPTCHA (ADR-021): a honeypot field, a signed
# render time that must be at least MINIMUM_FILL_TIME old, a per-IP rate limit
# and server-side validation. A filled honeypot or a missing or forged token is
# discarded silently, with the normal thank-you page, so a bot learns nothing.
class Public::EnquiriesController < Public::BaseController
  MINIMUM_FILL_TIME = 3.seconds
  TOO_FAST_MESSAGE = "Please take a moment to check your details, then send again.".freeze
  FIELDS = %i[ contact_name email company_name country service_choice timeline description consent ].freeze

  rate_limit to: 10, within: 1.hour, only: :create, with: -> { refuse_rate_limited }

  helper_method :form_token, :offered_services

  def new
    @lead = Lead.new
  end

  def create
    if (reason = discard_reason)
      Rails.logger.info("Enquiry discarded (#{reason})")
      return redirect_to contact_thanks_path
    end

    @lead = Lead.new(lead_params.merge(source: "website", submitted_ip: request.remote_ip,
                                       submitted_user_agent: request.user_agent.to_s.first(1_000).presence))

    if too_fast?
      @lead.validate
      @lead.errors.add(:base, TOO_FAST_MESSAGE)
      render :new, status: :unprocessable_content
    elsif @lead.save
      EnquiryMailer.deliver_for(@lead)
      Notifications::Notifier.enquiry_received(@lead)
      redirect_to contact_thanks_path
    else
      # The token already passed the timing check, so the corrected form keeps
      # it and can be sent again at once.
      @form_token = params[:form_token]
      render :new, status: :unprocessable_content
    end
  end

  def thanks
  end

  private
    def lead_params = params.expect(lead: FIELDS)

    def offered_services = @offered_services ||= Service.published.ordered.to_a

    # The form's render time, signed so it cannot be forged or moved earlier.
    def form_token = @form_token ||= token_verifier.generate(Time.current.to_i)

    def form_started_at
      token = params[:form_token]
      started_at = token_verifier.verified(token) if token.is_a?(String)
      started_at if started_at.is_a?(Integer)
    end

    def token_verifier = Rails.application.message_verifier("enquiry_form")

    def discard_reason
      if params[:website].present? then "honeypot"
      elsif form_started_at.nil? then "token"
      end
    end

    def too_fast? = Time.current.to_i - form_started_at < MINIMUM_FILL_TIME

    # Over the limit: the form again, with the visitor's answers kept.
    def refuse_rate_limited
      @lead = Lead.new(params[:lead].is_a?(ActionController::Parameters) ? lead_params : {})
      email = SiteSetting.current.contact_email.presence
      @lead.errors.add(:base, "You've sent several enquiries in a short time. Please try again later#{", or email #{email}" if email}.")
      render :new, status: :too_many_requests
    end
end
