import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "row", "query", "filter", "empty" ]

  connect() {
    this.apply()
  }

  apply() {
    const query = (this.hasQueryTarget ? this.queryTarget.value : "").trim().toLowerCase()
    const filter = this.filterTargets.find((button) => button.getAttribute("aria-pressed") === "true")?.dataset.filter || "all"
    let visible = 0

    this.rowTargets.forEach((row) => {
      const name = (row.dataset.name || "").toLowerCase()
      const matchesQuery = !query || row.dataset.phone.toLowerCase().includes(query) || row.dataset.source.toLowerCase().includes(query) || name.includes(query)
      const matchesFilter = filter === "all" || row.dataset.status === filter
      const show = matchesQuery && matchesFilter
      row.classList.toggle("hidden", !show)
      if (show) visible += 1
    })

    if (this.hasEmptyTarget) this.emptyTarget.classList.toggle("hidden", visible > 0)
  }

  choose(event) {
    const selected = event.currentTarget.dataset.filter
    this.filterTargets.forEach((button) => {
      const active = button.dataset.filter === selected
      button.setAttribute("aria-pressed", active ? "true" : "false")
      button.classList.toggle("bg-[#128c4a]", active)
      button.classList.toggle("text-white", active)
      button.classList.toggle("bg-white", !active)
      button.classList.toggle("ring-1", !active)
      button.classList.toggle("ring-[#d7e0db]", !active)
    })
    this.apply()
  }
}
