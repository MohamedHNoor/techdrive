import { Controller } from "@hotwired/stimulus"

// Fades and slides an element up as it scrolls into view, once. Content stays
// visible without JavaScript, and anything already on screen is left alone.
export default class extends Controller {
  connect() {
    // The hidden state is scoped under html.js, so it only applies once a script runs.
    document.documentElement.classList.add("js")
    this.reset()
    if (this.element.dataset.revealComplete === "true") return

    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (reduce || this.element.getBoundingClientRect().top < window.innerHeight) {
      this.element.dataset.revealComplete = "true"
      return
    }

    this.element.classList.add("reveal-pending")
    this.beforeCache = () => this.reset()
    document.addEventListener("turbo:before-cache", this.beforeCache, { once: true })
    this.observer = new IntersectionObserver(entries => {
      if (!entries.some(entry => entry.isIntersecting)) return

      this.element.dataset.revealComplete = "true"
      this.element.classList.add("is-revealed")
      this.observer.disconnect()
    }, { threshold: 0.15 })
    this.observer.observe(this.element)
  }

  disconnect() {
    document.removeEventListener("turbo:before-cache", this.beforeCache)
    this.reset()
  }

  reset() {
    this.observer?.disconnect()
    this.element.classList.remove("reveal-pending", "is-revealed")
  }
}
