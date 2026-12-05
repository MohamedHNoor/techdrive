# Places a component on the current page, for system specs of components that
# no screen uses yet. The app renders the ERB, the browser appends it to <main>
# and Stimulus connects its controllers as it would after a page load.
module ComponentInjection
  def inject_component(erb, id:)
    html = ApplicationController.render(inline: erb)
    page.execute_script(<<~JS, id, html)
      const wrapper = document.createElement("div")
      wrapper.id = arguments[0]
      wrapper.innerHTML = arguments[1]
      document.getElementById("main").append(wrapper)
    JS
    find("##{id}")
  end
end

RSpec.configure { |config| config.include ComponentInjection, type: :system }
