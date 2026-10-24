import { Controller } from "@hotwired/stimulus"

// Glides to in-page anchors (including the skip link) instead of jumping.
// Done per click rather than with CSS scroll-behavior, so Turbo page visits
// still land at the top instantly.
export default class extends Controller {
  follow(event) {
    const link = event.target.closest("a[href^='#']")
    if (!link || link.getAttribute("href") === "#") return

    const target = document.getElementById(decodeURIComponent(link.hash.slice(1)))
    if (!target) return

    event.preventDefault()
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    target.scrollIntoView({ behavior: reduce ? "auto" : "smooth", block: "start" })
    target.focus({ preventScroll: true })
    history.replaceState(history.state, "", link.hash)
  }
}
