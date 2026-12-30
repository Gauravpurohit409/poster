import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "row", "selectPage", "bar", "count", "broadcastIds", "blockIds", "optOutIds", "exportIds" ]

  connect() {
    this.sync()
  }

  toggle() {
    this.sync()
  }

  togglePage() {
    const checked = this.selectPageTarget.checked
    this.rowTargets.forEach((row) => { row.checked = checked })
    this.sync()
  }

  clear() {
    this.rowTargets.forEach((row) => { row.checked = false })
    if (this.hasSelectPageTarget) this.selectPageTarget.checked = false
    this.sync()
  }

  open(event) {
    const dialog = document.getElementById(event.params.id)
    dialog?.showModal()
    dialog?.querySelector("button, input, select")?.focus()
  }

  selectedIds() {
    return this.rowTargets.filter((row) => row.checked).map((row) => row.value)
  }

  sync() {
    const ids = this.selectedIds()
    this.countTarget.textContent = ids.length
    this.barTarget.classList.toggle("hidden", ids.length === 0)
    this.barTarget.classList.toggle("flex", ids.length > 0)
    if (this.hasSelectPageTarget) {
      this.selectPageTarget.checked = ids.length > 0 && ids.length === this.rowTargets.length
    }
    this.writeIds(this.broadcastIdsTarget, ids)
    this.writeIds(this.blockIdsTarget, ids)
    this.writeIds(this.optOutIdsTarget, ids)
    this.writeIds(this.exportIdsTarget, ids)
    this.element.querySelectorAll("[data-contact-selection-ids]").forEach((node) => this.writeIds(node, ids))
  }

  writeIds(node, ids) {
    node.innerHTML = ids.map((id) => `<input type="hidden" name="contact_ids[]" value="${id}">`).join("")
  }
}
