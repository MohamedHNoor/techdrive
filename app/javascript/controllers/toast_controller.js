import { Controller } from "@hotwired/stimulus"

// Flash toast (components/_toast). With a delay value the toast removes itself,
// pausing while it is hovered or holds focus; without one (alerts) it stays
// until dismissed.
export default class extends Controller {
  static values = { delay: Number }

  disconnect() {
    clearTimeout(this.timer)
  }

  // Runs on connect too, so it also starts the first timer.
  delayValueChanged() {
    this.start()
  }

  // mouseenter/mouseleave and focusin/focusout: hold the countdown while in use.
  pause(event) {
    if (event.type === "mouseenter") this.hovered = true
    if (event.type === "focusin") this.focused = true
    clearTimeout(this.timer)
  }

  resume(event) {
    if (event.type === "mouseleave") this.hovered = false
    if (event.type === "focusout") this.focused = this.element.contains(event.relatedTarget)
    this.start()
  }

  dismiss() {
    clearTimeout(this.timer)
    this.element.classList.add("is-leaving")
    const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    setTimeout(() => this.remove(), reduceMotion ? 0 : 200)
  }

  // Also runs before Turbo caches the page, so a back visit never replays the flash.
  remove() {
    this.element.remove()
  }

  // Never counts down while the toast is hovered or holds focus.
  start() {
    clearTimeout(this.timer)
    if (this.delayValue <= 0 || this.isInUse) return

    this.timer = setTimeout(() => this.dismiss(), this.delayValue)
  }

  get isInUse() {
    return this.hovered || this.focused
  }
}
