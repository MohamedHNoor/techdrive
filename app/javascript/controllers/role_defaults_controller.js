import { Controller } from "@hotwired/stimulus"

// Pre-ticks the permission checkboxes that suit the chosen staff role. It only
// ever ticks, so a permission the administrator chose is never cleared.
export default class extends Controller {
  static targets = [ "role" ]
  static values = { flags: Object }

  apply() {
    for (const flag of this.flagsValue[this.roleTarget.value] || []) {
      const checkbox = this.element.querySelector(`input[type=checkbox][name$="[can_${flag}]"]`)
      if (checkbox) checkbox.checked = true
    }
  }
}
