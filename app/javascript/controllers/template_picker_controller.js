import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "query", "tab", "card", "empty" ]

  connect() {
    this.category = "all"
    this.filter()
  }

  choose(event) {
    this.category = event.currentTarget.dataset.category
    this.tabTargets.forEach((tab) => {
      const active = tab.dataset.category === this.category
      tab.setAttribute("aria-pressed", active)
      tab.classList.toggle("bg-[#128c4a]", active)
      tab.classList.toggle("text-white", active)
      tab.classList.toggle("bg-white", !active)
      tab.classList.toggle("ring-1", !active)
      tab.classList.toggle("ring-[#d7e0db]", !active)
    })
    this.filter()
  }

  filter() {
    const query = (this.hasQueryTarget ? this.queryTarget.value : "").trim().toLowerCase()
    let visible = 0
    this.cardTargets.forEach((card) => {
      const haystack = `${card.dataset.name} ${card.dataset.body} ${card.dataset.language}`.toLowerCase()
      const categoryMatch = this.category === "all" || card.dataset.category === this.category
      const textMatch = !query || haystack.includes(query)
      const show = categoryMatch && textMatch
      card.classList.toggle("hidden", !show)
      if (show) visible += 1
    })
    if (this.hasEmptyTarget) this.emptyTarget.classList.toggle("hidden", visible > 0)
  }
}
