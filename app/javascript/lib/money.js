// Exact money maths for the proposal builder's previews, mirroring the server
// (Rounding.half_up, ProposalItem.parse_cents, Proposal.parse_basis_points and
// the money helper). Everything is BigInt, because cents times hundredths can
// pass what a Number holds exactly. Shared by the line-items and milestones
// controllers.
export const MAX_AMOUNT_CENTS = 100000000000000n
export const AMOUNT_FORMAT = /^(\d{1,3}(,\d{3})+|\d+)(\.\d{1,2})?$/
export const PERCENTAGE_FORMAT = /^\d{1,3}(\.\d{1,2})?$/
export const NOT_SHOWN = "—"
const CURRENCIES = [ "NZD", "USD" ]

// "1,250.5" as 125050n hundredths, or null when the text doesn't match.
export function hundredths(text, format) {
  text = text.trim()
  if (!format.test(text)) return null

  const [ units, fraction = "" ] = text.replaceAll(",", "").split(".")
  return BigInt(units) * 100n + BigInt(fraction.padEnd(2, "0"))
}

// Non-negative division rounded half up, like Rounding.half_up.
export function halfUp(numerator, denominator) {
  return (numerator * 2n + denominator) / (denominator * 2n)
}

// "NZD 1,250.00", like the money helper, for amounts from zero up.
export function money(cents, currency) {
  if (!CURRENCIES.includes(currency) || cents < 0n) return NOT_SHOWN

  const units = (cents / 100n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",")
  return `${currency} ${units}.${(cents % 100n).toString().padStart(2, "0")}`
}

// 1500n as "15", 1250n as "12.5", like Proposal.format_basis_points.
export function percentage(basisPoints) {
  const whole = basisPoints / 100n
  const rest = basisPoints % 100n
  return rest === 0n ? whole.toString() : `${whole}.${rest.toString().padStart(2, "0")}`.replace(/0$/, "")
}
