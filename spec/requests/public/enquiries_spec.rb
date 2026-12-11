require "rails_helper"

RSpec.describe "Enquiries", type: :request do
  def html = Nokogiri::HTML(response.body)
  def form_token(at = Time.current, value: at.to_i) = Rails.application.message_verifier("enquiry_form").generate(value)
  def token_time(token) = Rails.application.message_verifier("enquiry_form").verified(token)

  let(:service) { create(:service, name: "Business websites", status: "published") }
  let(:answers) do
    { contact_name: "Jordan Lee", email: "Jordan@Example.test", company_name: "Harbour & Co.", country: "NZ",
      service_choice: service.id, timeline: "asap", description: "A booking system for three clinics.", consent: "1" }
  end

  def submit(lead: answers, token: form_token(10.seconds.ago), website: "", user_agent: "Spec browser")
    post contact_path, params: { lead:, form_token: token, website: }, headers: { "User-Agent" => user_agent }
  end

  describe "GET /contact" do
    it "shows the enquiry form to signed-out visitors" do
      service
      create(:service, name: "Hidden draft", status: "draft")

      freeze_time do
        get contact_path

        expect(response).to have_http_status(:ok)
        expect(html.at("title").text).to eq("Start a project · TechDrive")
        expect(html.at("h1").text).to eq("Start a project")
        expect(token_time(html.at("input[type=hidden][name=form_token]")["value"])).to eq(Time.current.to_i)
      end

      form = html.at("form[action='/contact'][method=post]")
      expect(form.css("label").map { it.text.squish }).to include("Your name", "Email", "Company (optional)", "Country",
        "What do you need?", "When would you like to start?", "Tell us about your project",
        "I agree to TechDrive storing these details so it can reply to my enquiry.")
      expect(form.at("#lead_email")["autocomplete"]).to eq("email")
      country = form.at("[data-controller=searchable-select] select#lead_country")
      expect(country["autocomplete"]).to eq("country")
      expect(country.css("option").size).to eq(250)
      expect(country.at("option[value=NZ]").text).to eq("New Zealand")
      expect(form.css("#lead_service_choice option").map(&:text)).to eq([ "Choose a service", "Business websites", "Not sure yet" ])
      expect(form.css("#lead_timeline option").map(&:text)).to eq([ "Choose a timeline", "As soon as possible", "In 1 to 3 months",
                                                                     "In 3 to 6 months", "I'm flexible" ])
      expect(form.at("button[type=submit]").text).to eq("Send enquiry")
      expect(form.at("button[type=submit]")["data-turbo-submits-with"]).to eq("Sending…")
    end

    it "hides the honeypot field from people and screen readers" do
      get contact_path

      trap = html.at("input[name=website]")
      expect(trap.ancestors("[aria-hidden=true]")).not_to be_empty
      expect(trap.attributes.transform_values(&:value)).to include("tabindex" => "-1", "autocomplete" => "off", "value" => "")
    end

    it "says what happens next, and offers email only when the agency has an address" do
      get contact_path
      expect(html.css("aside ol li h3").map(&:text)).to eq([ "We read your enquiry", "We map it out", "We build it with you" ])
      expect(html.at("aside").text).not_to include("Prefer email?")
      expect(html.at("main a[href^='mailto:'], main a[href='/privacy']")).to be_nil

      SiteSetting.instance.update!(contact_email: "info@techdrive.dev")
      create(:page, slug: "privacy", status: "published")
      get contact_path

      expect(html.at("main a[href='mailto:info@techdrive.dev?subject=New%20project']").text).to eq("info@techdrive.dev")
      expect(html.at("main a[href='/privacy']").text).to eq("privacy policy")
    end

    it "answers only as HTML" do
      get "/contact.json"

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /contact" do
    it "stores the enquiry as a website lead and thanks the visitor" do
      expect { submit }.to change(Lead, :count).by(1)

      expect(response).to redirect_to(contact_thanks_path)
      expect(Lead.last).to have_attributes(contact_name: "Jordan Lee", email: "jordan@example.test", company_name: "Harbour & Co.",
        country: "NZ", service:, service_label: "Business websites", timeline: "asap", stage: "new", source: "website",
        consent_version: Lead::CONSENT_VERSION, submitted_ip: IPAddr.new("127.0.0.1"), submitted_user_agent: "Spec browser")
      expect(Lead.last.consent_given_at).to be_within(5.seconds).of(Time.current)

      follow_redirect!
      expect(html.at("h1").text).to eq("Thanks, your enquiry is in.")
      expect(response.body).to include("We read every enquiry and will reply by email.")
    end

    it "queues the acknowledgement and the agency notification for the stored enquiry" do
      expect { submit }.to have_enqueued_mail(EnquiryMailer, :acknowledgement).and have_enqueued_mail(EnquiryMailer, :new_lead_notification)

      expect(EmailDelivery.where(record: Lead.last).pluck(:action, :recipient, :status)).to contain_exactly(
        [ "acknowledgement", "jordan@example.test", "queued" ], [ "new_lead_notification", "admin@example.test", "queued" ])
      expect(response).to redirect_to(contact_thanks_path)
    end

    it "lets the lead managers know of the stored enquiry" do
      submit

      expect(NotificationJob).to have_been_enqueued.with("enquiry.received", Lead.sole).exactly(:once)
    end

    it "still thanks the visitor and keeps the enquiry when the notification cannot be queued" do
      allow_any_instance_of(NotificationJob).to receive(:enqueue)
        .and_raise(SolidQueue::Job::EnqueueError, "ActiveRecord::ConnectionNotEstablished: the queue database is down")
      allow(Rails.error).to receive(:report).and_call_original

      expect { submit }.to change(Lead, :count).by(1)

      expect(response).to redirect_to(contact_thanks_path)
      expect(Rails.error).to have_received(:report).with(instance_of(SolidQueue::Job::EnqueueError)).once
    end

    it "still thanks the visitor and keeps the enquiry when the emails cannot be queued" do
      allow_any_instance_of(EmailDeliveryJob).to receive(:enqueue)
        .and_raise(SolidQueue::Job::EnqueueError, "ActiveRecord::ConnectionNotEstablished: the queue database is down")
      allow(Rails.error).to receive(:report).and_call_original

      expect { submit }.to change(Lead, :count).by(1)

      expect(response).to redirect_to(contact_thanks_path)
      expect(EmailDelivery.where(record: Lead.last).pluck(:status, :error_class)).to eq([ %w[ failed SolidQueue::Job::EnqueueError ] ] * 2)
      expect(Rails.error).to have_received(:report).with(instance_of(SolidQueue::Job::EnqueueError)).twice
    end

    it "logs the emails as failed when the queue refuses them without raising" do
      allow_any_instance_of(EmailDeliveryJob).to receive(:enqueue).and_return(false)

      submit

      expect(response).to redirect_to(contact_thanks_path)
      expect(EmailDelivery.pluck(:status, :error_class, :error_message)).to eq(
        [ [ "failed", "ActiveJob::EnqueueError", "The delivery job was not enqueued" ] ] * 2)
    end

    it "sends no email or notification for an enquiry it does not store" do
      invalid = answers.merge(description: "")
      expect { submit(lead: invalid) }.not_to have_enqueued_job(NotificationJob)
      expect { submit(website: "https://spam.example") }.not_to have_enqueued_job(NotificationJob)
      expect { submit(token: form_token(1.second.ago)) }.not_to have_enqueued_job(NotificationJob)
      expect { submit(lead: invalid) }.not_to have_enqueued_mail
      expect { submit(lead: answers.merge(consent: "0")) }.not_to have_enqueued_mail
      expect { submit(website: "https://spam.example") }.not_to have_enqueued_mail
      expect { submit(token: "forged") }.not_to have_enqueued_mail
      expect { submit(token: form_token(1.second.ago)) }.not_to have_enqueued_mail

      expect(EmailDelivery.count).to eq(0)
    end

    it "keeps only the first 1,000 characters of the user agent" do
      submit(user_agent: "a" * 1_200)

      expect(Lead.last.submitted_user_agent).to eq("a" * 1_000)
    end

    it "never takes the source, stage or consent record from the form" do
      submit(lead: answers.merge(source: "referral", stage: "won", consent_given_at: 1.year.ago, consent_version: "old"))

      expect(Lead.last).to have_attributes(source: "website", stage: "new", consent_version: Lead::CONSENT_VERSION)
    end

    it "shows every problem and keeps the answers when the enquiry is invalid" do
      expect { submit(lead: answers.merge(contact_name: "Jordan <b>Lee</b>", email: "", description: "")) }.not_to change(Lead, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").css("li").map { it.text.squish }).to eq([ "Email can't be blank", "Project description can't be blank" ])
      expect(html.at("#lead_contact_name")["value"]).to eq("Jordan <b>Lee</b>")
      expect(response.body).not_to include("Jordan <b>Lee</b>")
      expect(html.at("#lead_email")["aria-describedby"]).to eq("lead_email_error")
    end

    it "refuses a country that is not on the list and keeps a chosen one when the form comes back" do
      expect { submit(lead: answers.merge(country: "XX")) }.not_to change(Lead, :count)
      expect(html.at("[role=alert]").text).to include("Country must be chosen from the list")
      expect(html.at("#lead_country")["aria-invalid"]).to eq("true")

      submit(lead: answers.merge(country: "GB", description: ""))
      expect(html.at("#lead_country option[selected]").text).to eq("United Kingdom")
    end

    it "needs consent" do
      expect { submit(lead: answers.merge(consent: "0")) }.not_to change(Lead, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(html.at("[role=alert]").text).to include("Consent is needed so we can reply")
    end

    it "refuses a service that is not offered" do
      expect { submit(lead: answers.merge(service_choice: create(:service, status: "draft").id)) }.not_to change(Lead, :count)

      expect(html.at("[role=alert]").text).to include("Service must be chosen from the list")
    end

    describe "spam protection" do
      before { allow(Rails.logger).to receive(:info).and_call_original }

      it "silently discards an enquiry with the honeypot filled" do
        expect { submit(website: "https://spam.example") }.not_to change(Lead, :count)

        expect(response).to redirect_to(contact_thanks_path)
        expect(Rails.logger).to have_received(:info).with("Enquiry discarded (honeypot)")
      end

      it "silently discards an enquiry without a genuine form token" do
        other_purpose = Rails.application.message_verifier("other").generate(1.minute.ago.to_i)
        [ nil, "", "forged", "#{form_token(1.minute.ago)}x", other_purpose, form_token(value: "soon"), [ form_token(1.minute.ago) ] ].each do |token|
          expect { submit(token:) }.not_to change(Lead, :count)
          expect(response).to redirect_to(contact_thanks_path), token.inspect
        end
        expect(Rails.logger).to have_received(:info).with("Enquiry discarded (token)").exactly(7).times
      end

      it "asks for another look when the form is sent too quickly, with a fresh token" do
        freeze_time do
          expect { submit(token: form_token(2.seconds.ago)) }.not_to change(Lead, :count)

          expect(response).to have_http_status(:unprocessable_content)
          expect(html.at("[role=alert]").text).to include("Please take a moment to check your details, then send again.")
          expect(html.at("#lead_contact_name")["value"]).to eq("Jordan Lee")
          expect(token_time(html.at("input[name=form_token]")["value"])).to eq(Time.current.to_i)
        end

        expect { submit(token: form_token(3.seconds.ago)) }.to change(Lead, :count).by(1)
      end

      it "keeps the token when the form comes back with a mistake, so a quick correction goes through" do
        get contact_path
        token = html.at("input[name=form_token]")["value"]
        travel 5.seconds

        expect { submit(lead: answers.merge(consent: "0"), token:) }.not_to change(Lead, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at("[role=alert]").text).not_to include("Please take a moment")
        expect(html.at("input[name=form_token]")["value"]).to eq(token)

        travel 2.seconds
        expect { submit(token: html.at("input[name=form_token]")["value"]) }.to change(Lead, :count).by(1)
        expect(response).to redirect_to(contact_thanks_path)
      end

      it "accepts a form left open for a long time" do
        expect { submit(token: form_token(3.days.ago)) }.to change(Lead, :count).by(1)
      end

      describe "rate limit" do
        # The test cache is a null store, so give the controller's store a real counter.
        let(:counter) { ActiveSupport::Cache::MemoryStore.new }

        before do
          allow(Public::EnquiriesController.cache_store).to receive(:increment) { |*args, **options| counter.increment(*args, **options) }
        end

        it "refuses the eleventh enquiry from one address within an hour, keeping the answers" do
          SiteSetting.instance.update!(contact_email: "info@techdrive.dev")
          10.times { submit(lead: answers.merge(description: "")) }
          expect(response).to have_http_status(:unprocessable_content)

          expect { submit }.not_to change(Lead, :count)

          expect(response).to have_http_status(:too_many_requests)
          expect(EmailDelivery.count).to eq(0)
          expect(html.at("[role=alert]").text.squish).to include(
            "You've sent several enquiries in a short time. Please try again later, or email info@techdrive.dev.")
          expect(html.at("#lead_contact_name")["value"]).to eq("Jordan Lee")
          expect(html.at("input[name=form_token]")).to be_present
        end

        it "says so without an email address when the agency has none" do
          10.times { submit(lead: answers.merge(description: "")) }
          submit(lead: "not a hash")

          expect(response).to have_http_status(:too_many_requests)
          expect(html.at("[role=alert]").text.squish).to include("Please try again later.")
          expect(html.at("#lead_contact_name")["value"]).to be_nil
        end
      end
    end
  end

  it "shows the thank-you page on its own" do
    get contact_thanks_path

    expect(response).to have_http_status(:ok)
    expect(html.at("title").text).to eq("Thanks · TechDrive")
    expect(html.at("main a.lp-btn[href='/']").text).to eq("Back to the home page")
  end
end
