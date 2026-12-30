import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "dialog", "panel", "status", "pictureInput", "transferUsername" ]
  static values = { openField: String }

  connect() {
    if (this.openFieldValue) {
      this.showPanel(this.openFieldValue)
      this.dialogTarget.showModal()
      const focusable = this.currentPanel()?.querySelector("input, select, textarea, button")
      focusable?.focus()
    }
  }

  open(event) {
    const field = event.params.field
    this.showPanel(field)
    this.dialogTarget.showModal()
    const focusable = this.currentPanel()?.querySelector("input, select, textarea, button")
    focusable?.focus()
  }

  close() {
    this.dialogTarget.close()
  }

  pickPicture() {
    this.pictureInputTarget.click()
  }

  pictureChosen() {
    if (this.pictureInputTarget.files.length === 0) return
    this.pictureInputTarget.form.requestSubmit()
  }

  confirmTransfer(event) {
    const username = event.params.username || this.transferUsernameTargets[0]?.value
    const input = this.element.querySelector("[data-profile-editor-target='transferUsername']")
    if (input && username) input.value = username
  }

  showPanel(field) {
    this.panelTargets.forEach((panel) => {
      panel.hidden = panel.dataset.field !== field
    })
  }

  currentPanel() {
    return this.panelTargets.find((panel) => !panel.hidden)
  }
}
