require "rails_helper"

RSpec.describe "Admin FAQs", type: :request do
  def html = Nokogiri::HTML(response.body)

  let(:faq_params) { { faq: { question: "How much does a website cost?", answer: "<p>We quote after scoping.</p>" } } }

  { "the administrator" => :admin, "staff with the content permission" => :staff_content }.each do |who, actor|
    describe who do
      before { sign_in_as(world.public_send(actor)) }

      it "adds, edits, publishes, reorders and deletes questions" do
        get new_admin_faq_path
        expect(response).to have_http_status(:ok)

        expect { post admin_faqs_path, params: faq_params }.to change(Faq, :count).by(1)
        expect(response).to redirect_to(admin_faqs_path)
        expect(flash[:notice]).to eq("Question added.")
        faq = Faq.last
        expect(faq).to have_attributes(question: "How much does a website cost?", status: "draft", position: 1)
        expect(faq.answer.to_plain_text).to eq("We quote after scoping.")

        patch admin_faq_path(faq), params: { faq: { question: "What does a website cost?" } }
        expect(response).to redirect_to(admin_faqs_path)
        expect(faq.reload.question).to eq("What does a website cost?")

        expect { post admin_faq_publication_path(faq) }.to change(AuditLog, :count).by(1)
        expect(faq.reload).to be_published

        second = create(:faq)
        patch admin_faq_position_path(second), params: { direction: "up" }
        expect(Faq.ordered).to eq([ second, faq ])

        get admin_faqs_path
        expect(html.css("ol[aria-label='FAQs in order'] li").map { it.at("p").text }).to eq([ second.question, "What does a website cost?" ])
        expect(html.at("a[href='#{admin_faqs_path}'][aria-current=page]")).to be_present

        expect { delete admin_faq_path(faq) }.to change(Faq, :count).by(-1)
        expect(flash[:notice]).to eq("Question deleted.")
      end

      it "shows errors and stores nothing for a blank question and answer" do
        post admin_faqs_path, params: { faq: { question: "", answer: "" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.at("[role=alert]").text).to include("Question can't be blank", "Answer can't be blank")
        expect(Faq.count).to eq(0)
      end
    end
  end

  describe "staff without the content permission" do
    it "are refused every action, change nothing and don't see FAQs in the sidebar" do
      faq = create(:faq)
      sign_in_as(world.staff_sam)

      get admin_faqs_path
      expect(response).to have_http_status(:forbidden)
      expect { post admin_faqs_path, params: faq_params }.not_to change(Faq, :count)
      expect(response).to have_http_status(:forbidden)
      patch admin_faq_path(faq), params: { faq: { question: "Hacked?" } }
      expect(response).to have_http_status(:forbidden)
      post admin_faq_publication_path(faq)
      expect(response).to have_http_status(:forbidden)
      expect { delete admin_faq_path(faq) }.not_to change(Faq, :count)
      expect(response).to have_http_status(:forbidden)
      expect(faq.reload).to have_attributes(question: faq.question, status: "draft")

      get admin_root_path
      expect(html.at("a[href='#{admin_faqs_path}']")).to be_nil
    end
  end
end
