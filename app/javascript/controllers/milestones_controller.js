import { Controller } from "@hotwired/stimulus"
import { AMOUNT_FORMAT, MAX_AMOUNT_CENTS, NOT_SHOWN, PERCENTAGE_FORMAT, halfUp, hundredths, money, percentage } from "lib/money"

// The proposal builder's payment schedule (docs/design-system.md, `milestones`,
// ADR-031): adds and removes milestones, shows the percentage or the amount
// input as Split by says, shows the card for the billing models with a
// schedule (or while milestones remain), and previews each milestone's amount
// and the running sum. It mirrors the server's rules, from the total the
// line-items controller previews: by percentage, each share of the total is
// rounded half up and, when every share is valid and they make exactly 100%,
// the last takes the remainder. The server works out the real amounts on save.
// Controllers connect in either order (a full page load registers line-items
// first, a Turbo visit milestones first), so connecting dispatches
// `milestones:connected`, which the form routes to line-items#refresh: whichever
// connects second, a totals event reaches this controller (F-52).
const SCHEDULE_BILLING_MODELS = [ "fixed_price", "milestone" ]
const FULL_SCHEDULE_BPS = 10000n

function sum(values) {
  return values.reduce((total, value) => total + value, 0n)
}

export default class extends Controller {
  static targets = [ "section", "hourlyNote", "billingModel", "split", "list", "template", "row", "addButton", "removeButton",
                     "summary" ]

  // The buttons do nothing without JavaScript, so they are shown only now.
  // Then it asks line-items for the totals, in case line-items connected first.
  connect() {
    this.nextIndex = Date.now()
    this.total = null
    this.currency = ""
    this.addButtonTarget.hidden = false
    this.removeButtonTargets.forEach((button) => { button.hidden = false })
    this.refresh()
    this.dispatch("connected")
  }

  // The line-items controller's previewed total (null while the tax rate is invalid) and currency.
  totals({ detail: { total, currency } }) {
    this.total = total
    this.currency = currency
    this.refresh()
  }

  add() {
    const html = this.templateTarget.innerHTML.replaceAll("NEW_MILESTONE", String(this.nextIndex++))
    this.listTarget.insertAdjacentHTML("beforeend", html)

    const row = this.visibleRows.at(-1)
    row.querySelector("[data-milestones-target~='removeButton']").hidden = false
    this.refresh()
    this.titleField(row).focus()
  }

  // A saved milestone is marked for removal and hidden, so the server deletes
  // it on save; a new one just goes. Focus moves to the next milestone, or Add
  // milestone, or the billing model when the card hides with the last one.
  remove(event) {
    const row = event.target.closest("[data-milestones-target~='row']")
    const rows = this.visibleRows
    const next = rows[rows.indexOf(row) + 1]

    if (row.querySelector("input[name$='[id]']")) {
      row.querySelector("[data-milestone-field='destroy']").value = "1"
      row.hidden = true
    } else {
      row.remove()
    }
    this.refresh()
    if (next) {
      this.titleField(next).focus()
    } else {
      ;(this.sectionTarget.hidden ? this.billingModelTarget : this.addButtonTarget).focus()
    }
  }

  refresh() {
    const rows = this.visibleRows
    const billingModel = this.billingModelTarget.value
    const byAmount = this.splitTarget.value === "amount"

    this.sectionTarget.hidden = !SCHEDULE_BILLING_MODELS.includes(billingModel) && rows.length === 0
    this.hourlyNoteTarget.hidden = !(billingModel === "hourly" && rows.length > 0)

    rows.forEach((row, index) => {
      row.querySelector("legend").textContent = `Milestone ${index + 1}`
      this.field(row, "percentageInput").hidden = byAmount
      this.field(row, "preview").hidden = byAmount
      this.field(row, "amountInput").hidden = !byAmount
    })

    if (byAmount) {
      this.refreshAmounts(rows)
    } else {
      this.refreshPercentages(rows)
    }
  }

  // Each previewed amount, and the percentages' sum against 100%.
  refreshPercentages(rows) {
    const shares = rows.map((row) => this.basisPoints(row))
    const total = sum(shares.filter((share) => share !== null))
    const amounts = this.percentageAmounts(shares, total)

    rows.forEach((row, index) => {
      this.field(row, "amountPreview").textContent = amounts[index] === null ? NOT_SHOWN : money(amounts[index], this.currency)
    })
    if (rows.length === 0) {
      this.summaryTarget.textContent = ""
    } else if (total === FULL_SCHEDULE_BPS) {
      this.summaryTarget.textContent = "Percentages add up to 100%."
    } else {
      this.summaryTarget.textContent = `Percentages add up to ${percentage(total)}% (100% needed).`
    }
  }

  // As the server: none while any share is invalid; otherwise each share of
  // the total rounded half up, the last taking the remainder at exactly 100%.
  percentageAmounts(shares, shareTotal) {
    if (this.total === null || shares.includes(null)) return shares.map(() => null)

    const amounts = shares.map((share) => halfUp(this.total * share, FULL_SCHEDULE_BPS))
    if (amounts.length > 0 && shareTotal === FULL_SCHEDULE_BPS) {
      amounts[amounts.length - 1] = this.total - sum(amounts.slice(0, -1))
    }
    return amounts
  }

  // The valid amounts' sum against the total.
  refreshAmounts(rows) {
    if (rows.length === 0) {
      this.summaryTarget.textContent = ""
      return
    }

    const given = sum(rows.map((row) => this.amountCents(row)).filter((cents) => cents !== null))
    const total = this.total === null ? NOT_SHOWN : money(this.total, this.currency)
    this.summaryTarget.textContent = `Amounts add up to ${money(given, this.currency)}. The total is ${total}.`
  }

  // Basis points from 0.01% to 100%, or null when the server would refuse the percentage.
  basisPoints(row) {
    const share = hundredths(this.field(row, "percentage").value, PERCENTAGE_FORMAT)
    return share !== null && share >= 1n && share <= FULL_SCHEDULE_BPS ? share : null
  }

  // Cents above zero and within the storage ceiling, or null when the server would refuse the amount.
  amountCents(row) {
    const cents = hundredths(this.field(row, "amount").value, AMOUNT_FORMAT)
    return cents !== null && cents > 0n && cents <= MAX_AMOUNT_CENTS ? cents : null
  }

  field(row, name) {
    return row.querySelector(`[data-milestone-field='${name}']`)
  }

  titleField(row) {
    return row.querySelector("input[name$='[title]']")
  }

  get visibleRows() {
    return this.rowTargets.filter((row) => !row.hidden)
  }
}
