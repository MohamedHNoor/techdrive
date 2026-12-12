import { Controller } from "@hotwired/stimulus"

// The proposal builder's lines (docs/design-system.md, `line-items`): adds and
// removes lines and previews each line's amount, the subtotal, the tax and the
// total. The server works out the real totals when the form is saved; this
// only mirrors its rules. Amounts and quantities are read as exact decimals,
// lines are rounded half up to whole cents and tax is rounded per line, all in
// BigInt, because quantity in hundredths times unit cents can pass what a
// Number holds exactly. A line with a value the server would refuse shows "—"
// and is left out of the totals.
const MAX_AMOUNT_CENTS = 100000000000000n
const MAX_QUANTITY_HUNDREDTHS = 9999999999n
const AMOUNT_FORMAT = /^(\d{1,3}(,\d{3})+|\d+)(\.\d{1,2})?$/
const QUANTITY_FORMAT = /^\d+(\.\d{1,2})?$/
const TAX_RATE_FORMAT = /^\d{1,3}(\.\d{1,2})?$/
const CURRENCIES = [ "NZD", "USD" ]
const NOT_SHOWN = "—"

// "1,250.5" as 125050n hundredths, or null when the text doesn't match.
function hundredths(text, format) {
  text = text.trim()
  if (!format.test(text)) return null

  const [ units, fraction = "" ] = text.replaceAll(",", "").split(".")
  return BigInt(units) * 100n + BigInt(fraction.padEnd(2, "0"))
}

// Non-negative division rounded half up, like Rounding.half_up.
function halfUp(numerator, denominator) {
  return (numerator * 2n + denominator) / (denominator * 2n)
}

// "NZD 1,250.00", like the money helper.
function money(cents, currency) {
  if (!CURRENCIES.includes(currency)) return NOT_SHOWN

  const units = (cents / 100n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",")
  return `${currency} ${units}.${(cents % 100n).toString().padStart(2, "0")}`
}

// 1500n as "15", 1250n as "12.5", like Proposal#tax_rate_percent.
function percentage(basisPoints) {
  const whole = basisPoints / 100n
  const rest = basisPoints % 100n
  return rest === 0n ? whole.toString() : `${whole}.${rest.toString().padStart(2, "0")}`.replace(/0$/, "")
}

export default class extends Controller {
  static targets = [ "list", "template", "line", "addButton", "removeButton", "currency", "taxRate", "taxLabel",
                     "taxName", "subtotal", "tax", "total" ]

  // The buttons do nothing without JavaScript, so they are shown only now.
  connect() {
    this.nextIndex = Date.now()
    this.addButtonTarget.hidden = false
    this.removeButtonTargets.forEach((button) => { button.hidden = false })
    this.refresh()
  }

  add() {
    const html = this.templateTarget.innerHTML.replaceAll("NEW_LINE", String(this.nextIndex++))
    this.listTarget.insertAdjacentHTML("beforeend", html)

    const line = this.visibleLines.at(-1)
    line.querySelector("[data-line-items-target~='removeButton']").hidden = false
    this.refresh()
    this.descriptionField(line).focus()
  }

  // A saved line is marked for removal and hidden, so the server deletes it on
  // save; a new line just goes. Focus moves to the next line, or Add line.
  remove(event) {
    const line = event.target.closest("[data-line-items-target~='line']")
    const lines = this.visibleLines
    const next = lines[lines.indexOf(line) + 1]

    if (line.querySelector("input[name$='[id]']")) {
      line.querySelector("[data-line-field='destroy']").value = "1"
      line.hidden = true
    } else {
      line.remove()
    }
    this.refresh()
    ;(next ? this.descriptionField(next) : this.addButtonTarget).focus()
  }

  refresh() {
    const currency = this.currencyTarget.value
    const rateText = this.taxRateTarget.value.trim()
    const rate = rateText === "" ? null : hundredths(rateText, TAX_RATE_FORMAT)
    const rateValid = rateText === "" || (rate !== null && rate <= 10000n)
    let subtotal = 0n
    let tax = 0n

    this.visibleLines.forEach((line, index) => {
      line.querySelector("legend").textContent = `Line ${index + 1}`
      const amount = this.lineAmount(line)
      line.querySelector("[data-line-field='amount']").textContent = amount === null ? NOT_SHOWN : money(amount, currency)
      if (amount === null) return

      subtotal += amount
      if (rate !== null && rateValid) tax += halfUp(amount * rate, 10000n)
    })

    this.subtotalTarget.textContent = money(subtotal, currency)
    if (!rateValid) {
      this.taxNameTarget.textContent = "Tax (check the rate)"
      this.taxTarget.textContent = NOT_SHOWN
      this.totalTarget.textContent = NOT_SHOWN
      return
    }
    this.taxNameTarget.textContent = rate === null ? "No tax" : `${this.taxLabelTarget.value.trim()} (${percentage(rate)}%)`
    this.taxTarget.textContent = money(tax, currency)
    this.totalTarget.textContent = money(subtotal + tax, currency)
  }

  // Quantity times unit amount in cents, rounded half up, or null when either is one the server would refuse.
  lineAmount(line) {
    const quantity = hundredths(line.querySelector("[data-line-field='quantity']").value, QUANTITY_FORMAT)
    const unitCents = hundredths(line.querySelector("[data-line-field='unit_amount']").value, AMOUNT_FORMAT)
    if (quantity === null || quantity <= 0n || quantity > MAX_QUANTITY_HUNDREDTHS) return null
    if (unitCents === null || unitCents > MAX_AMOUNT_CENTS) return null

    const amount = halfUp(quantity * unitCents, 100n)
    return amount > MAX_AMOUNT_CENTS ? null : amount
  }

  descriptionField(line) {
    return line.querySelector("input[name$='[description]']")
  }

  get visibleLines() {
    return this.lineTargets.filter((line) => !line.hidden)
  }
}
