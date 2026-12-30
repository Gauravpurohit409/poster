import { Controller } from "@hotwired/stimulus"

const TITLES = {
  about: "Edit about",
  address: "Edit address",
  description: "Edit description",
  email: "Edit email",
  websites: "Edit websites",
  vertical: "Edit category",
  display_name: "Edit display name",
  username: "Edit username",
  oba: "Apply for Official Business Account"
}

export default class extends Controller {
  static targets = [ "dialog", "panel", "status", "pictureInput", "transferUsername", "dialogTitle" ]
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

  fillUsername(event) {
    const input = this.element.querySelector("#profile_username")
    if (input) input.value = event.currentTarget.dataset.username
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
    if (this.hasDialogTitleTarget) {
      this.dialogTitleTarget.textContent = TITLES[field] || "Edit profile"
    }
  }

  currentPanel() {
    return this.panelTargets.find((panel) => !panel.hidden)
  }
}
