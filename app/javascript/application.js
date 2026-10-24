// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"

// Turbo keeps the existing <html> element, so carry each layout's resolved
// theme (public defaults dark, app areas light) across Turbo visits.
const THEMES = [ "nodeva-light", "nodeva-dark" ]
document.addEventListener("turbo:before-render", (event) => {
  const theme = event.detail.newBody.dataset.themeName
  if (THEMES.includes(theme)) document.documentElement.dataset.theme = theme
})
