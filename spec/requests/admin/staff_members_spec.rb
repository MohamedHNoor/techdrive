require "rails_helper"

RSpec.describe "Admin staff members", type: :request do
  include ActiveJob::TestHelper

  def html = Nokogiri::HTML(response.body)

  let(:invite_params) do
    { staff_member: { name: "Riley Staff", email_address: "riley@example.test", job_title: "Designer",
                      can_manage_leads: "0", can_manage_content: "1", can_view_finance: "0", can_manage_finance: "0" } }
  end

  describe "non-admin staff" do
    before { sign_in_as(world.staff_sam) }

    it "are refused every staff-management action with 403" do
      membership = world.admin.staff_membership

      get admin_staff_members_path
      expect(response).to have_http_status(:forbidden)
      get new_admin_staff_member_path
      expect(response).to have_http_status(:forbidden)
      expect { post admin_staff_members_path, params: invite_params }.not_to change(User, :count)
      expect(response).to have_http_status(:forbidden)
      get edit_admin_staff_member_path(membership)
      expect(response).to have_http_status(:forbidden)
      patch admin_staff_member_path(membership), params: { staff_member: { job_title: "Hacked" } }
      expect(response).to have_http_status(:forbidden)
      expect(membership.reload.job_title).to be_nil
    end

    it "get 403, not 404, for a membership that does not exist" do
      get edit_admin_staff_member_path(SecureRandom.uuid)

      expect(response).to have_http_status(:forbidden)
    end

    it "see no Staff link in the sidebar" do
      get admin_root_path

      expect(html.css("nav a").map(&:text).map(&:strip)).not_to include("Staff")
    end
  end

  context "as an administrator" do
    before { sign_in_as(world.admin) }

    describe "GET /admin/staff" do
      it "lists every staff member with role, status and permissions" do
        world.staff
        create(:user, :invited, :staff, name: "Riley <b>Staff</b>")
        world.staff_sam.update!(deactivated_at: Time.current)

        get admin_staff_members_path

        expect(response).to have_http_status(:ok)
        rows = html.css("ul[aria-label='Staff members'] > li").map { it.text.squish }
        expect(rows.size).to eq(5)
        expect(rows).to include(a_string_including("Avery Admin", "Administrator", "Active", "Every permission"),
          a_string_including("Fin Staff", "Staff", "Active", "View finance and Manage finance"),
          a_string_including("Sam Staff", "Deactivated", "No extra permissions"),
          a_string_including("Riley <b>Staff</b>", "Invited"))
        expect(html.css("nav a").map { it.text.strip }).to include("Staff")
      end

      it "runs the same number of queries however many staff there are" do
        world.staff
        count_queries = lambda do
          queries = 0
          counter = ->(*, payload) { queries += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) || payload[:cached] }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get admin_staff_members_path }
          queries
        end

        baseline = count_queries.call
        create_list(:user, 3, :staff)

        expect(count_queries.call).to eq(baseline)
      end
    end

    describe "inviting" do
      it "shows the invite form" do
        get new_admin_staff_member_path

        expect(response).to have_http_status(:ok)
        expect(html.css("select#staff_member_role option").map { [ it.text, it["value"] ] })
          .to eq([ %w[ Staff staff ], %w[ Developer developer ], [ "Customer support", "customer_support" ], %w[ Bookkeeper bookkeeper ] ])
        expect(html.at_css("select#staff_member_role option[selected]")&.[]("value")).to eq("staff")
        expect(html.css("input[type=checkbox]").map { it["name"] }).to eq(
          User::STAFF_FLAGS.map { "staff_member[can_#{it}]" })
      end

      it "invites the staff member and emails the link" do
        expect { post admin_staff_members_path, params: invite_params }
          .to change(User, :count).by(1).and have_enqueued_mail(InvitationMailer, :staff_invitation)

        expect(response).to redirect_to(admin_staff_members_path)
        expect(flash[:notice]).to eq("Invitation sent to riley@example.test.")
        expect(User.find_by(email_address: "riley@example.test").staff_membership).to have_attributes(can_manage_content: true)
      end

      it "saves the newer flags too" do
        post admin_staff_members_path,
          params: invite_params.deep_merge(staff_member: { can_access_support: "1", can_manage_projects: "1",
                                                           can_approve_time: "1", can_view_reports: "1" })

        expect(User.find_by(email_address: "riley@example.test").staff_membership)
          .to have_attributes(can_access_support: true, can_manage_projects: true, can_approve_time: true, can_view_reports: true)
      end

      it "invites with the chosen job role" do
        post admin_staff_members_path, params: invite_params.deep_merge(staff_member: { role: "developer" })

        expect(User.find_by(email_address: "riley@example.test").staff_membership.role).to eq("developer")
      end

      it "refuses the admin role with 422 and creates nothing" do
        expect { post admin_staff_members_path, params: invite_params.deep_merge(staff_member: { role: "admin" }) }
          .not_to change(User, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(StaffMembership.admin.count).to eq(1)
      end

      it "re-renders with errors for invalid input and creates nothing" do
        params = invite_params.deep_merge(staff_member: { name: "", can_manage_finance: "1" })

        expect { post admin_staff_members_path, params: params }.not_to change(User, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(html.css("#staff_member_name_error").text).to include("can't be blank")
        expect(html.css("#staff_member_can_manage_finance_error").text).to include("requires view finance")
      end
    end

    describe "editing" do
      let(:membership) { world.staff_sam.staff_membership }

      it "changes a member's role, job title and flags and records what changed" do
        patch admin_staff_member_path(membership),
          params: { staff_member: { role: "customer_support", job_title: "Lead", can_view_finance: "1", can_manage_leads: "0" } }

        expect(response).to redirect_to(admin_staff_members_path)
        expect(flash[:notice]).to eq("Saved Sam Staff.")
        expect(membership.reload).to have_attributes(role: "customer_support", job_title: "Lead", can_view_finance: true)
        expect(AuditLog.where(action: "staff.permissions_changed").sole).to have_attributes(actor: world.admin,
          auditable: world.staff_sam,
          metadata: { "changes" => { "role" => %w[ staff customer_support ], "job_title" => [ nil, "Lead" ],
                                     "can_view_finance" => [ false, true ] } })
      end

      it "never makes a member an administrator" do
        patch admin_staff_member_path(membership), params: { staff_member: { role: "admin", job_title: "Lead" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(membership.reload).to have_attributes(role: "staff", job_title: nil)
        expect(AuditLog.where(action: "staff.permissions_changed")).to be_empty
      end

      it "records nothing when the full form is saved unchanged with a blank job title" do
        get edit_admin_staff_member_path(membership)
        fields = html.css("form[action='#{admin_staff_member_path(membership)}'] input[name^='staff_member']")
        submitted = fields.each_with_object({}) do |field, values|
          next if field["type"] == "checkbox" && !field.key?("checked")

          values[field["name"]] = field["value"].to_s
        end
        expect(submitted).to include("staff_member[job_title]" => "")

        expect { patch admin_staff_member_path(membership), params: submitted }.not_to change(AuditLog, :count)

        expect(response).to redirect_to(admin_staff_members_path)
        expect(membership.reload.job_title).to be_nil
      end

      it "records nothing when nothing changed" do
        expect { patch admin_staff_member_path(membership), params: { staff_member: { can_manage_leads: "0" } } }
          .not_to change(AuditLog, :count)

        expect(response).to redirect_to(admin_staff_members_path)
      end

      it "keeps the administrator an administrator and edits only their job title" do
        own = world.admin.staff_membership

        patch admin_staff_member_path(own), params: { staff_member: { role: "staff", job_title: "Founder", can_manage_leads: "1" } }

        expect(own.reload).to have_attributes(role: "admin", job_title: "Founder", can_manage_leads: false)
      end

      it "shows the administrator's own page with every permission and no role or flag fields" do
        get edit_admin_staff_member_path(world.admin.staff_membership)

        expect(response.body).to include("Administrator · every permission")
        expect(html.at_css("#staff_member_role")).to be_nil
        expect(html.css("input[type=checkbox]")).to be_empty
        expect(html.at_css("#staff_member_job_title")).to be_present
      end

      it "refuses manage finance without view finance" do
        patch admin_staff_member_path(membership), params: { staff_member: { can_manage_finance: "1" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(membership.reload.can_manage_finance).to be(false)
        expect(AuditLog.where(action: "staff.permissions_changed")).to be_empty
      end

      it "returns 404 for an unknown membership" do
        get edit_admin_staff_member_path(SecureRandom.uuid)

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
