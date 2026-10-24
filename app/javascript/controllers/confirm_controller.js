import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Replaces the browser's confirm() for data-turbo-confirm with the
// components/_confirm dialog. Focus starts on Cancel and returns to the
// element that asked; the answer resolves exactly once, when the dialog closes.
export default class extends Controller {
  static targets = [ "message", "cancel", "accept" ]

  connect() {
    this.previousConfirm = Turbo.config.forms.confirm
    this.confirmMethod = (message, form, submitter) => this.ask(message, form, submitter)
    Turbo.config.forms.confirm = this.confirmMethod
  }

  disconnect() {
    if (Turbo.config.forms.confirm === this.confirmMethod) Turbo.config.forms.confirm = this.previousConfirm
    this.settle(false)
  }

  ask(message, form, submitter) {
    this.settle(false)
    this.opener = document.activeElement
    this.answer = false

    // Links with data-turbo-confirm reach Turbo as a hidden form, so also read the clicked element.
    const label = submitter?.dataset.confirmButton || form?.dataset.confirmButton || this.opener?.dataset?.confirmButton
    this.messageTarget.textContent = message
    this.acceptTarget.textContent = label || "Confirm"

    this.element.showModal()
    this.cancelTarget.focus()
    return new Promise((resolve) => { this.resolve = resolve })
  }

  accept() {
    this.answer = true
    this.element.close()
  }

  cancel() {
    this.answer = false
    this.element.close()
  }

  cancelOnBackdrop(event) {
    if (event.target === this.element) this.cancel()
  }

  // The dialog's close event covers Cancel, Confirm, Escape and the backdrop.
  closed() {
    this.opener?.focus()
    this.settle(this.answer)
  }

  settle(answer) {
    const resolve = this.resolve
    this.resolve = null
    resolve?.(answer)
  }
}
