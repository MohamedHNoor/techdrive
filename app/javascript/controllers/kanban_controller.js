import { Controller } from "@hotwired/stimulus"

// Kanban board (components/_kanban_column, _kanban_card): dropping a card on
// another column picks that column's stage in the card's own select and
// submits the card's form, the same request as choosing it and pressing Move.
// This is HTML5 drag and drop only; keyboard and touch users use the select.
export default class extends Controller {
  static targets = [ "column", "card" ]

  start(event) {
    this.dragged = event.currentTarget
    event.dataTransfer.effectAllowed = "move"
    // Firefox starts a drag only when it carries some data.
    event.dataTransfer.setData("text/plain", "")
  }

  over(event) {
    if (!this.dragged) return

    event.preventDefault()
    event.dataTransfer.dropEffect = "move"
    event.currentTarget.dataset.kanbanOver = ""
  }

  leave(event) {
    if (!event.currentTarget.contains(event.relatedTarget)) delete event.currentTarget.dataset.kanbanOver
  }

  drop(event) {
    event.preventDefault()
    const card = this.dragged
    const stage = event.currentTarget.dataset.kanbanStage
    this.end()
    if (!card || card.closest("[data-kanban-stage]").dataset.kanbanStage === stage) return

    const select = card.querySelector("select")
    select.value = stage
    select.form.requestSubmit()
  }

  end() {
    this.dragged = null
    this.columnTargets.forEach((column) => delete column.dataset.kanbanOver)
  }
}
