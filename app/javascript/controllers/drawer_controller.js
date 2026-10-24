import { Controller } from "@hotwired/stimulus"

// Off-canvas navigation (docs/design-system.md §6.1): a real button with
// aria-expanded, focus moves into the panel on open and back on close.
export default class extends Controller {
  static targets = [ "button", "panel", "backdrop", "close" ]
  static classes = [ "open" ]

  disconnect() {
    this.unlockScroll()
  }

  open() {
    this.element.classList.add(this.openClass)
    document.documentElement.style.overflow = "hidden"
    this.buttonTarget.setAttribute("aria-expanded", "true")
    this.closeTarget.focus()
  }

  close() {
    if (!this.isOpen) return

    this.element.classList.remove(this.openClass)
    this.unlockScroll()
    this.buttonTarget.setAttribute("aria-expanded", "false")
    this.buttonTarget.focus()
  }

  // A link to the page already shown just closes the drawer instead of
  // re-rendering the same page.
  follow(event) {
    if (event.currentTarget.getAttribute("aria-current") === "page") event.preventDefault()
    this.close()
  }

  closeOnEscape(event) {
    if (event.key === "Escape") this.close()
  }

  // The page behind the open drawer does not scroll.
  unlockScroll() {
    document.documentElement.style.overflow = ""
  }

  get isOpen() {
    return this.element.classList.contains(this.openClass)
  }
}
