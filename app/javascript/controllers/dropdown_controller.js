import { Controller } from "@hotwired/stimulus"

// Enhances a native <details> dropdown (components/_dropdown): Escape closes it
// and returns focus to the summary, and a click outside or on an item closes it.
export default class extends Controller {
  static targets = [ "summary" ]

  connect() {
    this.closeOnOutsideClick = this.closeOnOutsideClick.bind(this)
    this.closeOnEscape = this.closeOnEscape.bind(this)
  }

  disconnect() {
    this.stopListening()
  }

  // Document listeners exist only while the dropdown is open.
  toggled() {
    if (this.element.open) {
      document.addEventListener("click", this.closeOnOutsideClick)
      document.addEventListener("keydown", this.closeOnEscape)
    } else {
      this.stopListening()
    }
  }

  choose() {
    this.element.open = false
  }

  closeOnOutsideClick(event) {
    if (!this.element.contains(event.target)) this.element.open = false
  }

  closeOnEscape(event) {
    if (event.key !== "Escape") return

    this.element.open = false
    this.summaryTarget.focus()
  }

  stopListening() {
    document.removeEventListener("click", this.closeOnOutsideClick)
    document.removeEventListener("keydown", this.closeOnEscape)
  }
}
