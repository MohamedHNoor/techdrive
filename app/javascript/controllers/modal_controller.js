import { Controller } from "@hotwired/stimulus"

// Modal (components/_modal). showModal() traps focus and Escape closes it
// natively; every close returns focus to the trigger.
export default class extends Controller {
  static targets = [ "dialog", "trigger" ]

  disconnect() {
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  open() {
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  // A click on the <dialog> itself landed on the backdrop, outside the box.
  closeOnBackdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  restoreFocus() {
    this.triggerTarget.focus()
  }
}
