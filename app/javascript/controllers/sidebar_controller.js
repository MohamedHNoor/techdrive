import { Controller } from "@hotwired/stimulus"

// Collapses the desktop app sidebar to an icon rail and back. The choice is
// kept in the `sidebar` cookie so the server renders the same state on load.
export default class extends Controller {
  static targets = [ "toggle" ]
  static classes = [ "collapsed" ]

  toggle() {
    const collapsed = this.element.classList.toggle(this.collapsedClass)

    this.toggleTarget.setAttribute("aria-expanded", String(!collapsed))
    this.toggleTarget.setAttribute("aria-label", collapsed ? "Expand sidebar" : "Collapse sidebar")
    this.remember(collapsed ? "collapsed" : "expanded")
  }

  remember(value) {
    const secure = location.protocol === "https:" ? "; Secure" : ""
    document.cookie = `sidebar=${value}; path=/; max-age=31536000; SameSite=Lax${secure}`
  }
}
