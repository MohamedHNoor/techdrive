import { Controller } from "@hotwired/stimulus"

// Loads Trix only on pages with a rich text field (ADR-026). Trix defines its
// elements on the next tick after loading, so the heading is configured as <h2>
// before any editor parses its content. Files are refused: images come from
// the media library, and the model rejects attachments too.
export default class extends Controller {
  async connect() {
    await import("trix")
    window.Trix.config.blockAttributes.heading1.tagName = "h2"
  }

  refuseFile(event) {
    event.preventDefault()
  }

  removeAttachment(event) {
    event.attachment.remove()
  }
}
