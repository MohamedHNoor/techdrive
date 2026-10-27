# The administrator edits the agency details the public site shows. Every
# saved change is audited by column name only, never by value.
class Admin::SettingsController < Admin::BaseController
  before_action { authorize [ :admin, :settings ] }
  before_action { @site_setting = SiteSetting.instance }

  def show
  end

  def update
    @site_setting.assign_attributes(params.expect(site_setting: [ *SiteSetting::EDITABLE_ATTRIBUTES, *SiteSetting::SOCIAL_FIELDS ]))

    if save_with_audit
      redirect_to admin_settings_path, notice: "Settings saved."
    else
      render :show, status: :unprocessable_content
    end
  end

  private
    def save_with_audit
      changed = @site_setting.changed

      SiteSetting.transaction do
        next false unless @site_setting.save

        if changed.any?
          AuditLog.record!(action: "settings.changed", actor: Current.user, auditable: @site_setting, metadata: { changed: changed })
        end
        true
      end
    end
end
