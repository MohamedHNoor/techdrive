import { Controller } from "@hotwired/stimulus"

// The public site's ground: a field of characters on an 8 by 16 cell, drawn on one canvas.
// It maps the work the site describes: raw on one side (enquiries, invoices, re-typing
// scattered as noise) and resolved on the other (each one a row with its outcome), using
// the outcomes from the homepage promise. A pointer lens sorts the noise it passes over.
//
// layout "corridor": raw left, a clear column over the text, resolved right (phones: a strip).
// layout "side": the field sits beside the text, raw turning into rows from left to right.
// layout "raw": noise and loose fragments only, the problems before anything is sorted.
// layout "resolved": rows only, the end of the story, for the closing band.
// seed: any string (the section id), so each panel on the site sorts its own arrangement.
// live: true runs it at 30 fps with a pause key; otherwise it is one still frame that
// only redraws for the pointer. It stops off screen, in a hidden tab and under reduced motion.
const RAMP = " .:-=+*#%@"
const RAW_WORDS = [ "enquiry", "invoice", "spreadsheet", "re-typed", "email", "phone message", "update?" ]
const RESOLVED = [ [ "enquiry", "answered" ], [ "job", "entered once" ], [ "client", "can see progress" ] ]
const CELL_W = 8
const CELL_H = 16

export default class extends Controller {
  static targets = [ "canvas", "clear", "toggle" ]
  static values = { live: Boolean, layout: { type: String, default: "corridor" }, tone: { type: String, default: "paper" }, seed: String }

  connect() {
    document.documentElement.classList.add("js")
    this.pen = this.canvasTarget.getContext("2d")
    this.reduce = window.matchMedia("(prefers-reduced-motion: reduce)")
    this.paused = false
    this.visible = false
    this.s = [ ...this.seedValue ].reduce((h, ch) => (Math.imul(h, 31) + ch.charCodeAt(0)) | 0, 7) >>> 0
    this.t = 24 + (this.s % 400)

    this.frame = this.frame.bind(this)
    this.sync = this.sync.bind(this)
    this.move = this.move.bind(this)
    this.leave = this.leave.bind(this)

    this.resizer = new ResizeObserver(() => this.resize())
    this.resizer.observe(this.element)
    this.watcher = new IntersectionObserver(([ entry ]) => { this.visible = entry.isIntersecting; this.sync() })
    this.watcher.observe(this.element)
    document.addEventListener("visibilitychange", this.sync)
    this.reduce.addEventListener("change", this.sync)
    this.element.addEventListener("pointermove", this.move)
    this.element.addEventListener("pointerleave", this.leave)

    if (this.hasToggleTarget) this.toggleTarget.hidden = !this.liveValue || this.reduce.matches
    document.fonts?.ready.then(() => this.resize())
  }

  disconnect() {
    cancelAnimationFrame(this.raf)
    this.raf = null
    this.resizer.disconnect()
    this.watcher.disconnect()
    document.removeEventListener("visibilitychange", this.sync)
    this.reduce.removeEventListener("change", this.sync)
    this.element.removeEventListener("pointermove", this.move)
    this.element.removeEventListener("pointerleave", this.leave)
  }

  toggle() {
    this.paused = !this.paused
    this.toggleTarget.textContent = this.paused ? "Play motion" : "Pause motion"
    this.toggleTarget.setAttribute("aria-pressed", String(this.paused))
    this.sync()
  }

  move(event) {
    const box = this.canvasTarget.getBoundingClientRect()
    this.pointer = { x: event.clientX - box.left, y: event.clientY - box.top }
    if (!this.raf) this.request()
  }

  leave() {
    this.pointer = null
    if (!this.raf) this.request()
  }

  request() {
    if (this.pending) return
    this.pending = requestAnimationFrame(() => { this.pending = null; this.draw() })
  }

  sync() {
    if (this.hasToggleTarget) this.toggleTarget.hidden = !this.liveValue || this.reduce.matches
    const run = this.liveValue && !this.paused && this.visible && !document.hidden && !this.reduce.matches
    if (run && !this.raf) {
      this.last = 0
      this.raf = requestAnimationFrame(this.frame)
    } else if (!run && this.raf) {
      cancelAnimationFrame(this.raf)
      this.raf = null
    }
  }

  frame(now) {
    this.raf = requestAnimationFrame(this.frame)
    if (this.last && now - this.last < 33) return
    this.t += this.last ? Math.min(now - this.last, 100) / 1000 : 0.033
    this.last = now
    this.draw()
  }

  resize() {
    const canvas = this.canvasTarget
    const box = canvas.getBoundingClientRect()
    if (!box.width || !box.height) return

    const ratio = Math.min(window.devicePixelRatio || 1, 2)
    canvas.width = Math.round(box.width * ratio)
    canvas.height = Math.round(box.height * ratio)
    this.pen.setTransform(ratio, 0, 0, ratio, 0, 0)
    this.width = box.width
    this.height = box.height
    this.cols = Math.floor(box.width / CELL_W)
    this.rows = Math.floor(box.height / CELL_H)
    this.cells = new Array(this.cols * this.rows)

    const style = getComputedStyle(canvas)
    const names = this.toneValue === "graphite"
      ? [ "--color-graphite-glyph-1", "--color-graphite-glyph-2", "--color-graphite-glyph-3", "--color-accent-2", "--color-graphite-ink" ]
      : [ "--color-glyph-1", "--color-glyph-2", "--color-glyph-3", "--color-glyph-4", "--color-accent-deep" ]
    this.colors = names.map(name => style.getPropertyValue(name).trim())
    this.font = `500 11px ${style.fontFamily}`
    this.regions(box, style)
    this.draw()
  }

  // Column bounds for each part of the field, in cells.
  regions(box, style) {
    const cols = this.cols
    // Rows end two cells inside the page's content edge, never in the gutter.
    const page = document.documentElement.clientWidth
    const inner = Math.min(page, parseFloat(style.getPropertyValue("--container")) || page)
    const contentRight = (page - inner) / 2 + inner - (parseFloat(style.getPropertyValue("--gutter")) || 0)
    this.endCol = Math.min(cols, Math.floor((contentRight - box.left) / CELL_W)) - 2
    this.strip = this.layoutValue === "corridor" && box.width < 640

    if (this.layoutValue === "corridor" && !this.strip && this.hasClearTarget) {
      const text = this.clearTarget.getBoundingClientRect()
      this.clearFrom = Math.max(0, Math.floor((text.left - box.left) / CELL_W) - 3)
      this.clearTo = Math.min(cols, Math.ceil((text.right - box.left) / CELL_W) + 3)
    } else if (this.strip) {
      this.clearFrom = Math.floor(cols * 0.46)
      this.clearTo = Math.ceil(cols * 0.54)
    } else if (this.layoutValue === "raw") {
      this.clearFrom = cols
      this.clearTo = cols
    } else if (this.layoutValue === "side") {
      this.clearFrom = Math.floor(cols * 0.42)
      this.clearTo = Math.floor(cols * 0.5)
    } else {
      this.clearFrom = 0
      this.clearTo = Math.floor(cols * 0.12)
    }
  }

  draw() {
    if (!this.cols || !this.colors) return
    const { pen, cols, rows, cells } = this
    cells.fill(undefined)

    this.place(cells)
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        const i = r * cols + c
        if (cells[i] === undefined) cells[i] = this.cell(c, r)
      }
    }

    pen.clearRect(0, 0, this.width, this.height)
    pen.font = this.font
    pen.textAlign = "center"
    pen.textBaseline = "middle"
    for (let tier = 0; tier < this.colors.length; tier++) {
      pen.fillStyle = this.colors[tier]
      for (let i = 0; i < cells.length; i++) {
        const cell = cells[i]
        if (!cell || cell[1] !== tier) continue
        pen.fillText(cell[0], (i % cols) * CELL_W + CELL_W / 2, Math.floor(i / cols) * CELL_H + CELL_H / 2)
      }
    }
  }

  // Words first: raw fragments drifting on the noisy side, then each resolved row with its
  // subject, a run written left to right, and its outcome once the run completes.
  place(cells) {
    const { cols, rows, t } = this
    // A word is written whole or not at all: inside the field, clear of the text column,
    // short of the content edge and, when alone, clear of anything already placed.
    const write = (text, c, r, tier, alone = false, end = this.endCol) => {
      if (r < 1 || r >= rows - 1 || c < 1 || c + text.length > end) return
      for (let k = -1; k <= text.length; k++) {
        const col = c + k
        if (this.cleared(col)) return
        if (alone && cells[r * cols + col] !== undefined) return
      }
      for (let k = -1; k <= text.length; k++) {
        cells[r * cols + c + k] = k < 0 || k === text.length ? null : [ text[k], tier ]
      }
    }
    const s = this.s

    const raw = this.rawSpan()
    if (raw > 12) {
      RAW_WORDS.forEach((word, n) => {
        const r = 2 + Math.floor(hash(n + s, 11) * (rows - 4))
        const span = raw + word.length
        const c = Math.floor((hash(n + s, 5) * span + t * (0.6 + hash(n, 3) * 0.8)) % span) - word.length + this.rawStart()
        write(word, c, r, this.layoutValue === "raw" ? 3 : 2, true, Math.min(this.endCol, this.rawEnd()))
      })
    }

    const from = this.resolvedStart()
    const width = this.resolvedEnd() - from
    if (width < 16) return
    for (let k = 0, r = 2; r < rows - 2; k++, r += 2) {
      const [ subject, outcome ] = RESOLVED[(k + s) % RESOLVED.length]
      const run = Math.max(4, Math.floor(width - subject.length - outcome.length - 4 - hash(k + s, 9) * width * 0.3))
      const progress = (this.t * 0.06 + hash(k + s, 2)) % 1
      const written = Math.min(1, progress / 0.7)
      write(subject, from, r, 3)
      for (let n = 0; n < run; n++) {
        const col = from + subject.length + 1 + n
        if (col >= this.endCol) break
        cells[r * cols + col] = n < Math.floor(run * written) ? [ "=", 1 ] : [ ".", 0 ]
      }
      if (written === 1) write(outcome, from + subject.length + run + 2, r, 4)
    }
  }

  cell(c, r) {
    const { cols, rows } = this
    if (this.cleared(c)) return null

    const edge = Math.min(r, rows - 1 - r)
    const vertical = edge < 3 ? edge / 3 : 1
    let density = 0
    if (c < this.resolvedStart() || this.layoutValue === "resolved") {
      const n = fbm(c * 0.09 + this.t * 0.05 + (this.s % 97), r * 0.17 - this.t * 0.02)
      // The raw panel is the problem itself, so it runs denser and reaches the darkest tiers.
      density = (this.layoutValue === "raw" ? smooth(0.3, 0.74, n) : smooth(0.4, 0.86, n)) * this.fade(c) * vertical
      if (this.layoutValue === "resolved") density *= 1 - smooth(this.clearTo - 6, this.clearTo, c)
    } else if (r % 2 === 1) {
      density = hash(c, r) < 0.05 ? 0.2 : 0
    }

    if (this.pointer) {
      const dx = (c * CELL_W + CELL_W / 2 - this.pointer.x) / 110
      const dy = (r * CELL_H + CELL_H / 2 - this.pointer.y) / 110
      const near = 1 - Math.sqrt(dx * dx + dy * dy)
      if (near > 0) {
        density = Math.min(1, density + near * 0.4)
        if (density > 0.2 && r % 2 === 0) return [ "=", Math.min(4, 1 + Math.floor(near * 3)) ]
      }
    }

    if (density < 0.08) return null
    const glyph = RAMP[Math.min(RAMP.length - 1, Math.floor(density * RAMP.length))]
    const tier = density < 0.3 ? 0 : density < 0.5 ? 1 : density < 0.7 ? 2 : density < 0.9 ? 3 : 4
    return [ glyph, tier ]
  }

  cleared(c) {
    if (this.layoutValue === "resolved") return c < this.clearFrom
    return c >= this.clearFrom && c < this.clearTo
  }

  // How strongly the noise shows: thinning toward the clear column so no text sits on it.
  fade(c) {
    if (this.layoutValue === "resolved") return 1
    const distance = this.clearFrom - c
    return smooth(0, 10, distance)
  }

  rawStart() { return 0 }
  rawSpan() { return this.layoutValue === "resolved" ? 0 : this.clearFrom }
  rawEnd() { return this.layoutValue === "raw" ? this.cols - 1 : this.clearFrom }
  resolvedStart() { return this.layoutValue === "resolved" ? this.clearTo + 2 : this.clearTo + 2 }
  resolvedEnd() { return this.endCol }
}

function hash(x, y) {
  let h = (Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263)) | 0
  h = Math.imul(h ^ (h >>> 13), 1274126177)
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296
}

function noise(x, y) {
  const xi = Math.floor(x)
  const yi = Math.floor(y)
  const xf = x - xi
  const yf = y - yi
  const u = xf * xf * (3 - 2 * xf)
  const v = yf * yf * (3 - 2 * yf)
  const a = hash(xi, yi)
  const b = hash(xi + 1, yi)
  const c = hash(xi, yi + 1)
  const d = hash(xi + 1, yi + 1)
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
}

function fbm(x, y) {
  return noise(x, y) * 0.55 + noise(x * 2.1, y * 2.1) * 0.3 + noise(x * 4.3, y * 4.3) * 0.15
}

function smooth(edge0, edge1, x) {
  const t = Math.min(1, Math.max(0, (x - edge0) / (edge1 - edge0)))
  return t * t * (3 - 2 * t)
}
