# Chrome 158 rejects the origin "*" that Capybara 3.40 sends to
# Storage.clearDataForOrigin when it resets a session, so every system spec
# errored with "invalid argument: * is not a valid URL". The app keeps no
# local or session storage, so clearing every cookie is the whole reset; this
# swaps only that one call for Network.clearBrowserCookies, which every Chrome
# supports. Remove this file once a Capybara release stops sending "*".
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

module ChromeStorageReset
  private
    def execute_cdp(cmd, params = {})
      return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

      super("Network.clearBrowserCookies")
    end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeStorageReset)
