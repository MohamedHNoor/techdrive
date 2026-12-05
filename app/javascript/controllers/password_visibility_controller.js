import { Controller } from "@hotwired/stimulus"

// Shows or hides the characters typed into a password field. The button starts
// hidden, since it can do nothing without JavaScript, and the field goes back
// to hidden characters on submit so the browser still treats it as a password.
export default class extends Controller {
  static targets = [ "input", "button" ]

  connect() {
    this.form = this.element.closest("form")
    this.concealOnSubmit = () => this.conceal()
    this.form?.addEventListener("submit", this.concealOnSubmit)
    this.conceal()
    this.buttonTarget.hidden = false
  }

  disconnect() {
    this.form?.removeEventListener("submit", this.concealOnSubmit)
  }

  toggle() {
    this.set(this.inputTarget.type === "password")
  }

  conceal() {
    this.set(false)
  }

  set(visible) {
    this.inputTarget.type = visible ? "text" : "password"
    this.buttonTarget.setAttribute("aria-pressed", String(visible))
  }
}
