import { Controller } from "@hotwired/stimulus"

// Homepage hero demo: tabs (or, on phones, a disclosure dropdown) pick a
// scenario and a switch flips every scenario between "the problem" and "with
// TechDrive". Tabs follow the WAI-ARIA pattern, the dropdown closes on Escape or
// an outside click, and a polite live region says which view is showing.
export default class extends Controller {
  static targets = [ "tab", "panel", "view", "announce", "picker", "pickerToggle", "pickerMenu", "pickerCurrent", "option" ]

  select(event) {
    this.show(this.tabTargets.indexOf(event.currentTarget))
  }

  navigate(event) {
    const last = this.tabTargets.length - 1
    const current = this.tabTargets.indexOf(event.currentTarget)
    const next = { ArrowRight: current + 1, ArrowLeft: current - 1, Home: 0, End: last }[event.key]
    if (next === undefined) return

    event.preventDefault()
    const index = (next + last + 1) % (last + 1)
    this.show(index)
    this.tabTargets[index].focus()
  }

  toggle(event) {
    const view = event.currentTarget.dataset.demoView
    if (view === this.element.dataset.view) return

    this.element.dataset.view = view
    this.element.classList.add("is-explored")
    this.viewTargets.forEach(button => button.setAttribute("aria-pressed", String(button.dataset.demoView === view)))
    if (this.hasAnnounceTarget) {
      this.announceTarget.textContent = view === "solved" ? "Showing it solved with TechDrive" : "Showing the problem"
    }
  }

  togglePicker() {
    this.pickerMenuTarget.hidden ? this.openPicker() : this.closePicker()
  }

  openPicker() {
    this.pickerMenuTarget.hidden = false
    this.pickerToggleTarget.setAttribute("aria-expanded", "true")
    const current = this.optionTargets.find(option => option.getAttribute("aria-current") === "true")
    ;(current || this.optionTargets[0]).focus()
  }

  closePicker({ focus = false } = {}) {
    if (this.pickerMenuTarget.hidden) return

    this.pickerMenuTarget.hidden = true
    this.pickerToggleTarget.setAttribute("aria-expanded", "false")
    if (focus) this.pickerToggleTarget.focus()
  }

  pick(event) {
    this.show(Number(event.currentTarget.dataset.index))
    this.closePicker({ focus: true })
  }

  pickerKeydown(event) {
    if (event.key === "Escape") {
      this.closePicker({ focus: true })
      return
    }
    if (this.pickerMenuTarget.hidden) return

    const last = this.optionTargets.length - 1
    const current = this.optionTargets.indexOf(document.activeElement)
    const next = { ArrowDown: current + 1, ArrowUp: current - 1, Home: 0, End: last }[event.key]
    if (next === undefined) return

    event.preventDefault()
    this.optionTargets[(next + last + 1) % (last + 1)].focus()
  }

  closePickerOutside(event) {
    if (!this.pickerTarget.contains(event.target)) this.closePicker()
  }

  show(index) {
    this.tabTargets.forEach((tab, i) => {
      tab.setAttribute("aria-selected", String(i === index))
      tab.tabIndex = i === index ? 0 : -1
    })
    this.panelTargets.forEach((panel, i) => { panel.hidden = i !== index })
    this.pickerCurrentTargets.forEach((label, i) => { label.hidden = i !== index })
    this.optionTargets.forEach((option, i) => option.setAttribute("aria-current", String(i === index)))
  }
}
