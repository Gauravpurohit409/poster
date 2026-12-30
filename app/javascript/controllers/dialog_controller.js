import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { id: String }

  connect() {
    this.dialog = this.element.tagName === "DIALOG" ? this.element : null
    if (this.dialog) {
      this.dialog.addEventListener("keydown", this.trap)
      this.dialog.addEventListener("close", this.restoreFocus)
    }
  }

  disconnect() {
    if (this.dialog) {
      this.dialog.removeEventListener("keydown", this.trap)
      this.dialog.removeEventListener("close", this.restoreFocus)
    }
  }

  open(event) {
    const id = event?.params?.id || this.idValue
    const dialog = id ? document.getElementById(id) : this.dialog
    if (!dialog) return

    this.lastFocus = document.activeElement
    dialog.showModal()
    const focusable = dialog.querySelector("button, [href], input, select, textarea")
    focusable?.focus()
  }

  close() {
    const dialog = this.dialog || this.element.closest("dialog")
    dialog?.close()
  }

  trap = (event) => {
    if (event.key !== "Tab" || !this.dialog) return

    const nodes = [ ...this.dialog.querySelectorAll("button, [href], input, select, textarea") ].filter((node) => !node.disabled)
    if (nodes.length === 0) return

    const first = nodes[0]
    const last = nodes[nodes.length - 1]
    if (event.shiftKey && document.activeElement === first) {
      event.preventDefault()
      last.focus()
    } else if (!event.shiftKey && document.activeElement === last) {
      event.preventDefault()
      first.focus()
    }
  }

  restoreFocus = () => {
    this.lastFocus?.focus()
  }
}
