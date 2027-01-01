import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "step", "indicator", "reviewName", "reviewTemplate", "reviewAudience", "reviewConsent", "reviewNote", "reviewMedia",
    "reviewVariables", "reviewCost", "reviewSchedule", "source", "contactsPanel", "pastePanel", "csvPanel", "consentPanel",
    "consentSkip", "summaryTotal", "summaryDuplicates", "summaryInvalid", "summaryOptedOut", "variable",
    "sendMode", "scheduleFields", "scheduleDate", "scheduleTime", "mapping"
  ]
  static values = { index: { type: Number, default: 1 }, previewUrl: String, invalidUrl: String, header: String, body: String }

  connect() {
    this.element.dataset.campaignWizardReady = "true"
    this.show(this.indexValue)
    this.sourceChanged()
    this.scheduleChanged()
    this.mappingChanged()
  }

  mappingChanged() {
    this.refreshMappedPreview()
    this.fillReview()
  }

  next() {
    if (this.indexValue === 1 && !this.namePresent()) return
    if (this.indexValue === 2 && !this.audienceReady()) return
    this.show(Math.min(this.indexValue + 1, 4))
    if (this.indexValue >= 3) this.fillReview()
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

    const submitter = event.submitter
    const intent = submitter?.value || submitter?.getAttribute("value") || "draft"
    if (intent === "draft") return

    const media = this.element.querySelector("[data-media-invalid='true']")
    if (media) {
      event.preventDefault()
      this.show(2)
      media.querySelector("input")?.focus()
      return
    }

    if (!this.audienceReady()) {
      event.preventDefault()
      this.show(2)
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
      const active = current === step
      indicator.classList.toggle("is-current", active)
      indicator.classList.toggle("is-done", current < step)
      indicator.classList.toggle("bg-[#e7f6ee]", active)
      indicator.classList.toggle("ring-[#128c4a]", active)
      indicator.classList.toggle("bg-white", !active)
      indicator.classList.toggle("ring-[#e2e8e4]", !active)
    })
    if (step >= 3) this.fillReview()
  }

  chooseTag() {
    this.selectContactMode("tag")
  }

  chooseList() {
    this.selectContactMode("list")
  }

  selectContactMode(mode) {
    const input = this.element.querySelector(`[name='contact_selection'][value='${mode}']`)
    if (input) {
      input.checked = true
      input.closest("label")?.classList.remove("hidden")
    }
    this.refreshSummary()
  }

  sourceChanged() {
    const source = this.selectedSource()
    if (this.hasContactsPanelTarget) this.contactsPanelTarget.classList.toggle("hidden", source !== "contacts")
    if (this.hasPastePanelTarget) this.pastePanelTarget.classList.toggle("hidden", source !== "paste")
    if (this.hasCsvPanelTarget) this.csvPanelTarget.classList.toggle("hidden", source !== "csv")
    this.sourceTargets.forEach((input) => {
      const label = input.closest("label")
      if (!label) return
      const active = input.checked
      label.classList.toggle("bg-[#128c4a]", active)
      label.classList.toggle("text-white", active)
      label.classList.toggle("bg-white", !active)
      label.classList.toggle("ring-1", !active)
      label.classList.toggle("ring-[#d7e0db]", !active)
    })
    this.refreshSummary()
  }

  scheduleChanged() {
    const scheduled = this.sendModeTargets.find((input) => input.checked)?.value === "schedule"
    if (this.hasScheduleFieldsTarget) this.scheduleFieldsTarget.classList.toggle("hidden", !scheduled)
    this.fillReview()
  }

  async refreshSummary() {
    if (!this.previewUrlValue) return
    const form = this.element.querySelector("#campaign-form")
    if (!form) return

    const body = new FormData(form)
    body.delete("_method")
    try {
      const response = await fetch(this.previewUrlValue, {
        method: "POST",
        headers: { Accept: "application/json", "X-CSRF-Token": this.csrfToken() },
        body
      })
      if (!response.ok) return
      const data = await response.json()
      this.summary = data
      if (this.hasSummaryTotalTarget) this.summaryTotalTarget.textContent = data.total
      if (this.hasSummaryDuplicatesTarget) this.summaryDuplicatesTarget.textContent = data.duplicates_removed
      if (this.hasSummaryInvalidTarget) this.summaryInvalidTarget.textContent = (data.invalid_numbers || []).length
      if (this.hasSummaryOptedOutTarget) this.summaryOptedOutTarget.textContent = data.opted_out_excluded
      const needsConsent = Boolean(data.needs_consent) || this.selectedSource() !== "contacts"
      if (this.hasConsentPanelTarget) this.consentPanelTarget.classList.toggle("hidden", !needsConsent)
      if (this.hasConsentSkipTarget) this.consentSkipTarget.classList.toggle("hidden", needsConsent)
      this.fillReview()
    } catch (_error) {
      // Keep the last summary if the preview request fails.
    }
  }

  async downloadInvalid(event) {
    event.preventDefault()
    const form = this.element.querySelector("#campaign-form")
    if (!form || !this.invalidUrlValue) return
    const body = new FormData(form)
    body.delete("_method")
    const response = await fetch(this.invalidUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": this.csrfToken() },
      body
    })
    if (!response.ok) return
    const blob = await response.blob()
    const url = URL.createObjectURL(blob)
    const link = document.createElement("a")
    link.href = url
    link.download = "invalid_numbers.csv"
    link.click()
    URL.revokeObjectURL(url)
  }

  fillReview() {
    const name = this.element.querySelector("[name='campaign[name]']")
    const consent = this.element.querySelector("[name='consent_confirmed']")
    const mediaFile = this.element.querySelector("[name='campaign[media]']")
    const mediaUrl = this.element.querySelector("[name='campaign[media_url]']")
    const total = this.summary?.total
    const fallback = this.audienceCount()

    if (this.hasReviewNameTarget) this.reviewNameTarget.textContent = name?.value || "Untitled campaign"
    if (this.hasReviewAudienceTarget) {
      const count = total ?? fallback
      this.reviewAudienceTarget.textContent = `${count} recipient${count === 1 ? "" : "s"}`
    }
    if (this.hasReviewConsentTarget) {
      const skipped = this.selectedSource() === "contacts" && this.summary && !this.summary.needs_consent
      this.reviewConsentTarget.textContent = skipped ? "Opted-in contacts" : (consent?.checked ? "Opt-in confirmed" : "Opt-in not confirmed")
    }
    if (this.hasReviewMediaTarget) {
      this.reviewMediaTarget.textContent = mediaFile?.files?.[0]?.name || mediaUrl?.value || "No media"
    }
    if (this.hasReviewVariablesTarget) {
      const values = this.variableTargets.map((input) => {
        const mapping = this.mappingTargets.find((select) => select.dataset.variableKey === input.dataset.variableKey)
        const token = this.mappingToken(mapping)
        const fallback = input.value ? ` (fallback ${input.value})` : ""
        return `${input.dataset.variableLabel || input.dataset.variableKey}: ${token}${fallback}`
      })
      this.reviewVariablesTarget.textContent = values.length ? values.join(" · ") : "None"
    }
    if (this.hasReviewCostTarget && this.summary?.estimated_cost) {
      this.reviewCostTarget.textContent = `$${Number(this.summary.estimated_cost).toFixed(4)} estimate`
    }
    if (this.hasReviewScheduleTarget) {
      const scheduled = this.sendModeTargets.find((input) => input.checked)?.value === "schedule"
      if (scheduled) {
        const date = this.hasScheduleDateTarget ? this.scheduleDateTarget.value : ""
        const time = this.hasScheduleTimeTarget ? this.scheduleTimeTarget.value : ""
        this.reviewScheduleTarget.textContent = date && time ? `${date} ${time} ${this.element.dataset.timezone || ""}`.trim() : "Scheduled"
      } else {
        this.reviewScheduleTarget.textContent = "Send now"
      }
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
    const source = this.selectedSource()
    const audience = this.element.querySelector("[name='audience_text']")
    const file = this.element.querySelector("[name='audience_file']")
    const consent = this.element.querySelector("[name='consent_confirmed']")
    const note = this.element.querySelector("[name='consent_source_note']")
    const picked = this.element.querySelector("[name='contact_selection'][value='picked']")
    const phones = this.element.querySelectorAll("[name='contact_phones[]']:checked")
    let hasAudience = false
    if (source === "contacts") {
      hasAudience = !picked?.checked || phones.length > 0 || (this.summary?.total || 0) > 0
    } else if (source === "csv") {
      hasAudience = Boolean(file?.files?.[0] || (this.summary?.total || 0) > 0)
    } else {
      hasAudience = Boolean(audience?.value.trim() || file?.files?.[0])
    }
    if (!hasAudience) {
      audience?.focus()
      return false
    }
    const needsConsent = this.consentPanelTarget && !this.consentPanelTarget.classList.contains("hidden")
    if (needsConsent && consent && !consent.checked) {
      consent.reportValidity()
      consent.setCustomValidity("Confirm that everyone on the list opted in")
      consent.reportValidity()
      consent.setCustomValidity("")
      return false
    }
    if (needsConsent && note && !note.value.trim()) {
      note.reportValidity()
      note.setCustomValidity("Say where the opt-in was collected")
      note.reportValidity()
      note.setCustomValidity("")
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

  audienceCount() {
    const source = this.selectedSource()
    if (source === "contacts") {
      const picked = this.element.querySelector("[name='contact_selection'][value='picked']")
      if (picked?.checked) return this.element.querySelectorAll("[name='contact_phones[]']:checked").length
      return this.element.querySelectorAll("[name='contact_phones[]']").length
    }
    const audience = this.element.querySelector("[name='audience_text']")
    return (audience?.value || "").split(/\n/).map((line) => line.trim()).filter(Boolean).length
  }

  selectedSource() {
    return this.sourceTargets.find((input) => input.checked)?.value || "paste"
  }

  mappingToken(select) {
    if (!select || select.value === "fixed") return "Fixed value"
    const option = select.selectedOptions[0]
    return option?.textContent?.trim() || select.value
  }

  refreshMappedPreview() {
    const header = this.fillMappedText(this.headerValue, "header")
    const body = this.fillMappedText(this.bodyValue, "body")
    this.element.querySelectorAll("[data-campaign-preview='header']").forEach((node) => {
      node.textContent = header
      node.classList.toggle("hidden", !header)
    })
    this.element.querySelectorAll("[data-campaign-preview='body']").forEach((node) => {
      node.textContent = body
    })
  }

  fillMappedText(text, prefix) {
    return String(text || "").replace(/\{\{(\d+)\}\}/g, (_match, number) => {
      const key = `${prefix}_${number}`
      const mapping = this.mappingTargets.find((select) => select.dataset.variableKey === key)
      const fallback = this.variableTargets.find((input) => input.dataset.variableKey === key)
      if (!mapping) return `{{${number}}}`
      if (mapping.value === "fixed") return fallback?.value || `{{${number}}}`
      return this.mappingToken(mapping)
    })
  }

  csrfToken() {
    return document.querySelector("meta[name='csrf-token']")?.content || ""
  }

  stepNumberFor(field) {
    const panel = field.closest("[data-campaign-wizard-target='step']")
    return panel ? Number(panel.dataset.step) : this.indexValue
  }
}
