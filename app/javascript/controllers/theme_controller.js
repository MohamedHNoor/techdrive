import { Controller } from "@hotwired/stimulus"

// Site-wide light/dark toggle (ADR-027). The server reads the `theme` cookie
// to render <html data-theme>, so the choice survives reloads with no flash.
export default class extends Controller {
  toggle() {
    const root = document.documentElement
    const dark = root.dataset.theme !== "nodeva-dark"

    root.dataset.theme = dark ? "nodeva-dark" : "nodeva-light"
    this.remember(dark ? "dark" : "light")
    this.element.setAttribute("aria-label", dark ? "Switch to light mode" : "Switch to dark mode")
  }

  remember(value) {
    const secure = location.protocol === "https:" ? "; Secure" : ""
    document.cookie = `theme=${value}; path=/; max-age=31536000; SameSite=Lax${secure}`
  }
}
