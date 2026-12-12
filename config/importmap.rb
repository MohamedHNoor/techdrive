# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
# Shared modules for controllers, such as the builder's money maths.
pin_all_from "app/javascript/lib", under: "lib"
# Rich text editor: loaded only by the rich-text controller, never preloaded.
# @rails/actiontext is not pinned: it only handles uploads, which are off (ADR-026).
pin "trix", preload: false
