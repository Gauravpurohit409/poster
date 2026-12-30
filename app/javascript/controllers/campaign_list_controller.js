import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "form", "range", "customDates" ]

  connect() {
    this.toggleCustomDates()
  }

  debounceSearch() {
    clearTimeout(this.searchTimeout)
    this.searchTimeout = setTimeout(() => this.submit(), 300)
  }

  rangeChanged() {
    this.toggleCustomDates()
    if (this.rangeTarget.value !== "custom") this.submit()
  }

  submit() {
    this.formTarget.requestSubmit()
  }

  toggleCustomDates() {
    if (!this.hasCustomDatesTarget || !this.hasRangeTarget) return

    this.customDatesTarget.classList.toggle("hidden", this.rangeTarget.value !== "custom")
  }
}
