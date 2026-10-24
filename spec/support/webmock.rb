require "webmock/rspec"

# Specs never reach the network. Localhost stays open for Capybara and Selenium.
WebMock.disable_net_connect!(allow_localhost: true)
