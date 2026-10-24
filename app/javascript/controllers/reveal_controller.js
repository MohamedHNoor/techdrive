import { Controller } from "@hotwired/stimulus"

// Fades and slides an element up as it scrolls into view, once. Content stays
// visible without JavaScript, and anything already on screen is left alone.
export default class extends Controller {
  connect() {
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (reduce || this.element.getBoundingClientRect().top < window.innerHeight) return

    this.element.classList.add("reveal-pending")
    this.observer = new IntersectionObserver(entries => {
      if (!entries.some(entry => entry.isIntersecting)) return

      this.element.classList.add("is-revealed")
      this.observer.disconnect()
    }, { threshold: 0.15 })
    this.observer.observe(this.element)
  }

  disconnect() {
    this.observer?.disconnect()
  }
}
