import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "step", "indicator", "reviewName", "reviewTemplate", "reviewAudience", "reviewConsent", "reviewNote", "reviewMedia" ]
  static values = { index: { type: Number, default: 1 } }

  connect() {
    this.element.dataset.campaignWizardReady = "true"
    this.show(this.indexValue)
  }

  next() {
    if (this.indexValue === 1 && !this.namePresent()) return
    if (this.indexValue === 2 && !this.audienceReady()) return
    this.show(Math.min(this.indexValue + 1, 3))
    if (this.indexValue === 3) this.fillReview()
  }

  back() {
    this.show(Math.max(this.indexValue - 1, 1))
  }

  jump(event) {
    const step = Number(event.currentTarget.dataset.step)
    if (step < this.indexValue) this.show(step)
  }

  submit(event) {
    const form = event.target
    if (!(form instanceof HTMLFormElement)) return

    const media = this.element.querySelector("[data-media-invalid='true']")
    if (media) {
      event.preventDefault()
      this.show(2)
      media.querySelector("input")?.focus()
      return
    }

    const invalid = form.querySelector(":invalid")
    if (invalid) {
      event.preventDefault()
      this.show(this.stepNumberFor(invalid))
      invalid.reportValidity()
    }
  }

  show(step) {
    this.indexValue = step
    this.stepTargets.forEach((panel) => {
      const active = Number(panel.dataset.step) === step
      panel.classList.toggle("is-active", active)
      panel.hidden = !active
    })
    this.indicatorTargets.forEach((indicator) => {
      const current = Number(indicator.dataset.step)
      indicator.classList.toggle("is-current", current === step)
      indicator.classList.toggle("is-done", current < step)
    })
    if (step === 3) this.fillReview()
  }

  fillReview() {
    const name = this.element.querySelector("[name='campaign[name]']")
    const audience = this.element.querySelector("[name='audience_text']")
    const file = this.element.querySelector("[name='audience_file']")
    const consent = this.element.querySelector("[name='consent_confirmed']")
    const note = this.element.querySelector("[name='consent_source_note']")
    const mediaFile = this.element.querySelector("[name='campaign[media]']")
    const mediaUrl = this.element.querySelector("[name='campaign[media_url]']")
    const numbers = (audience?.value || "").split(/\n/).map((line) => line.trim()).filter(Boolean)

    if (this.hasReviewNameTarget) this.reviewNameTarget.textContent = name?.value || "Untitled campaign"
    if (this.hasReviewAudienceTarget) {
      this.reviewAudienceTarget.textContent = file?.files?.[0]
        ? `CSV ${file.files[0].name}`
        : `${numbers.length} number${numbers.length === 1 ? "" : "s"}`
    }
    if (this.hasReviewConsentTarget) this.reviewConsentTarget.textContent = consent?.checked ? "Opt-in confirmed" : "Opt-in not confirmed"
    if (this.hasReviewNoteTarget) this.reviewNoteTarget.textContent = note?.value || "—"
    if (this.hasReviewMediaTarget) {
      this.reviewMediaTarget.textContent = mediaFile?.files?.[0]?.name || mediaUrl?.value || "No media"
    }
  }

  namePresent() {
    const name = this.element.querySelector("[name='campaign[name]']")
    if (!name) return true
    if (name.value.trim()) return true
    name.reportValidity()
    return false
  }

  audienceReady() {
    const audience = this.element.querySelector("[name='audience_text']")
    const file = this.element.querySelector("[name='audience_file']")
    const consent = this.element.querySelector("[name='consent_confirmed']")
    const note = this.element.querySelector("[name='consent_source_note']")
    const hasAudience = Boolean(audience?.value.trim() || file?.files?.[0])
    if (!hasAudience) {
      audience?.focus()
      return false
    }
    if (consent && !consent.checked) {
      consent.reportValidity()
      return false
    }
    if (note && !note.value.trim()) {
      note.reportValidity()
      return false
    }
    const media = this.element.querySelector("[data-controller~='media-field']")
    const mediaFile = this.element.querySelector("[name='campaign[media]']")
    const mediaUrl = this.element.querySelector("[name='campaign[media_url]']")
    const hasMedia = Boolean(mediaFile?.files?.[0] || mediaUrl?.value.trim())
    if (media && !hasMedia) {
      const error = media.querySelector("[data-media-field-target='error']")
      if (error) {
        error.textContent = "Add a file or paste a public link."
        error.classList.remove("hidden")
      }
      media.querySelector("input")?.focus()
      return false
    }
    if (media && media.dataset.mediaInvalid === "true" && hasMedia) {
      const error = media.querySelector("[data-media-field-target='error']")
      if (error && !error.classList.contains("hidden") && error.textContent) {
        media.querySelector("input")?.focus()
        return false
      }
    }
    return true
  }

  stepNumberFor(field) {
    const panel = field.closest("[data-campaign-wizard-target='step']")
    return panel ? Number(panel.dataset.step) : this.indexValue
  }
}
