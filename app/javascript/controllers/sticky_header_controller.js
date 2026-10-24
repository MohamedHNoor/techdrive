import { Controller } from "@hotwired/stimulus"

// Marks the sticky header once the page scrolls past the top, so CSS can fade
// in a shadow and a more solid background.
export default class extends Controller {
  static classes = [ "scrolled" ]

  connect() {
    this.update = this.update.bind(this)
    window.addEventListener("scroll", this.update, { passive: true })
    this.update()
  }

  disconnect() {
    window.removeEventListener("scroll", this.update)
  }

  update() {
    if (this.frame) return

    this.frame = requestAnimationFrame(() => {
      this.frame = null
      this.element.classList.toggle(this.scrolledClass, window.scrollY > 8)
    })
  }
}
