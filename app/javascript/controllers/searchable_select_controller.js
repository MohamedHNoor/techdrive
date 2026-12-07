import { Controller } from "@hotwired/stimulus"

// A native <select> made searchable (the enquiry form's country list). The
// select stays in the form, hidden, and keeps the value. A button styled like
// it opens a panel with a search box above the options: typing filters them
// (case and accents ignored, matches at the start of a word first), Up and
// Down move, Enter picks, Escape closes. The button takes the select's id, so
// its label and the error summary's link land on it. Without JavaScript the
// plain select still works.
export default class extends Controller {
  static targets = [ "select" ]
  static values = { search: { type: String, default: "Search" }, empty: { type: String, default: "No matches" } }

  connect() {
    this.teardown() // a page restored from Turbo's cache still holds the last copy
    this.build()
  }

  disconnect() {
    this.teardown()
  }

  toggle() {
    this.isOpen ? this.close({ focus: true }) : this.open()
  }

  // Pressing the button while the list is open keeps focus in the search box,
  // so the click closes the list instead of the focus change closing it first.
  triggerPress(event) {
    if (this.isOpen) event.preventDefault()
  }

  triggerKeydown(event) {
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      this.open()
    } else if (event.key.length === 1 && !event.ctrlKey && !event.metaKey && !event.altKey && event.key !== " ") {
      event.preventDefault()
      this.open(event.key)
    }
  }

  searchKeydown(event) {
    switch (event.key) {
      case "ArrowDown": event.preventDefault(); this.move(1); break
      case "ArrowUp": event.preventDefault(); this.move(-1); break
      case "PageDown": event.preventDefault(); this.move(8); break
      case "PageUp": event.preventDefault(); this.move(-8); break
      case "Enter":
        event.preventDefault()
        if (this.active) this.choose(this.active)
        break
      case "Escape":
        event.preventDefault()
        event.stopPropagation()
        this.close({ focus: true })
        break
    }
  }

  filter() {
    const query = fold(this.search.value)
    const first = [], rest = []
    for (const option of this.options) {
      const matched = option.key.includes(query)
      option.item.hidden = !matched
      if (matched) (option.key.startsWith(query) || option.key.includes(` ${query}`) ? first : rest).push(option)
    }
    this.visible = [ ...first, ...rest ]
    this.list.append(...this.visible.map(option => option.item))
    this.emptyMessage.hidden = this.visible.length > 0
    this.status.textContent = query ? `${this.visible.length} ${this.visible.length === 1 ? "result" : "results"}` : ""
    this.activate(query ? this.visible[0] : (this.selected || this.visible[0]))
  }

  // Clicks inside the list keep focus in the search box.
  keepFocus(event) {
    event.preventDefault()
  }

  pick(event) {
    const option = this.optionFor(event.target)
    if (option) this.choose(option)
  }

  hover(event) {
    const option = this.optionFor(event.target)
    if (option && option !== this.active) this.activate(option, { scroll: false })
  }

  clickOutside(event) {
    if (this.isOpen && !this.wrapper.contains(event.target)) this.close()
  }

  focusOut(event) {
    if (this.isOpen && !this.popup.contains(event.relatedTarget)) this.close()
  }

  // Shows the select's current choice on the button and in the list; autofill
  // can change the hidden select too.
  sync() {
    const choice = this.selectTarget.selectedOptions[0]
    this.valueText.textContent = choice?.text || ""
    this.selected = this.options.find(option => option.value === this.selectTarget.value)
    for (const option of this.options) option.item.setAttribute("aria-selected", option === this.selected)
  }

  // private

  get isOpen() {
    return this.popup && !this.popup.hidden
  }

  open(text = "") {
    this.popup.hidden = false
    this.trigger.setAttribute("aria-expanded", "true")
    this.search.value = text
    this.filter()
    this.search.focus()
  }

  close({ focus = false } = {}) {
    this.popup.hidden = true
    this.trigger.setAttribute("aria-expanded", "false")
    this.search.removeAttribute("aria-activedescendant")
    if (focus) this.trigger.focus()
  }

  choose(option) {
    this.selectTarget.value = option.value
    this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.close({ focus: true })
  }

  move(step) {
    if (this.visible.length === 0) return
    const index = this.visible.indexOf(this.active)
    const next = index === -1 ? 0 : Math.min(Math.max(index + step, 0), this.visible.length - 1)
    this.activate(this.visible[next])
  }

  activate(option, { scroll = true } = {}) {
    this.active?.item.classList.remove("is-active")
    this.active = option
    if (!option) return this.search.removeAttribute("aria-activedescendant")

    option.item.classList.add("is-active")
    this.search.setAttribute("aria-activedescendant", option.item.id)
    if (scroll) option.item.scrollIntoView({ block: "nearest" })
  }

  optionFor(target) {
    const item = target.closest("[role=option]")
    return item && this.options.find(option => option.item === item)
  }

  build() {
    const select = this.selectTarget
    const id = select.id
    const label = this.element.querySelector(`label[for="${id}"]`)
    if (label && !label.id) label.id = `${id}_label`

    select.dataset.searchableSelectId = id
    select.id = `${id}_native`
    select.hidden = true

    this.wrapper = element("div", { class: "searchable-select", "data-searchable-select-generated": "",
      "data-action": "click@document->searchable-select#clickOutside focusout->searchable-select#focusOut" })
    this.valueText = element("span", { id: `${id}_value`, class: "searchable-select-value" })
    this.trigger = element("button", {
      type: "button", id, class: `${select.className} searchable-select-trigger`,
      "aria-haspopup": "listbox", "aria-expanded": "false", "aria-controls": `${id}_listbox`,
      "aria-labelledby": [ label?.id, this.valueText.id ].filter(Boolean).join(" "),
      "aria-describedby": select.getAttribute("aria-describedby"), "aria-invalid": select.getAttribute("aria-invalid"),
      "data-action": "mousedown->searchable-select#triggerPress click->searchable-select#toggle keydown->searchable-select#triggerKeydown"
    })
    this.trigger.append(this.valueText)

    this.search = element("input", {
      type: "text", class: "input w-full searchable-select-search", role: "combobox", "aria-label": this.searchValue,
      "aria-autocomplete": "list", "aria-expanded": "true", "aria-controls": `${id}_listbox`, autocomplete: "off",
      spellcheck: "false", "data-action": "input->searchable-select#filter keydown->searchable-select#searchKeydown"
    })
    this.list = element("ul", {
      role: "listbox", id: `${id}_listbox`, class: "searchable-select-list", "aria-labelledby": label?.id,
      "data-action": "mousedown->searchable-select#keepFocus click->searchable-select#pick mousemove->searchable-select#hover"
    })
    this.options = Array.from(select.options).filter(option => option.value !== "").map((option, index) => ({
      value: option.value,
      key: fold(option.text),
      item: element("li", { role: "option", id: `${id}_option_${index}`, "aria-selected": "false" }, option.text)
    }))
    this.list.append(...this.options.map(option => option.item))
    this.visible = this.options
    this.emptyMessage = element("p", { class: "searchable-select-empty", hidden: "" }, this.emptyValue)
    this.status = element("p", { class: "sr-only", role: "status" })

    this.popup = element("div", { class: "searchable-select-popup", hidden: "" })
    this.popup.append(this.search, this.list, this.emptyMessage, this.status)
    this.wrapper.append(this.trigger, this.popup)
    select.after(this.wrapper)
    this.sync()
  }

  teardown() {
    this.element.querySelectorAll("[data-searchable-select-generated]").forEach(node => node.remove())
    const select = this.hasSelectTarget && this.selectTarget
    if (select && select.dataset.searchableSelectId) {
      select.id = select.dataset.searchableSelectId
      delete select.dataset.searchableSelectId
      select.hidden = false
    }
    this.popup = null
    this.active = null
  }
}

function element(tag, attributes = {}, text = "") {
  const node = document.createElement(tag)
  for (const [ name, value ] of Object.entries(attributes)) {
    if (value !== null && value !== undefined) node.setAttribute(name, value)
  }
  if (text) node.textContent = text
  return node
}

// Lower case, accents and curly apostrophes folded, so "cote d'ivoire" finds "Côte d’Ivoire".
function fold(text) {
  return text.normalize("NFKD").replace(/\p{Mn}/gu, "").replace(/’/g, "'").toLowerCase().trim()
}
