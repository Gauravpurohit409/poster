import { Controller } from "@hotwired/stimulus"

// Reloads the page while something is finishing in the background.
export default class extends Controller {
  static values = { seconds: { type: Number, default: 3 } }

  connect() {
    this.timer = setTimeout(() => window.Turbo.visit(window.location.href, { action: "replace" }), this.secondsValue * 1000)
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
