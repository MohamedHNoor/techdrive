import { Controller } from "@hotwired/stimulus"

// Brings its element into view and focus once the page has rendered, for a
// redirect whose #fragment Turbo can't see: it follows redirects with fetch,
// which drops the fragment, then scrolls to the top. Waiting a frame lets that
// scroll run first. The controller then removes itself, so the copy of the page
// Turbo caches for Back doesn't scroll again. Used after a note is added to a
// lead (feature 18).
export default class extends Controller {
  connect() {
    requestAnimationFrame(() => {
      this.element.scrollIntoView({ block: "start" })
      this.element.focus({ preventScroll: true })
      this.element.removeAttribute("data-controller")
    })
  }
}
