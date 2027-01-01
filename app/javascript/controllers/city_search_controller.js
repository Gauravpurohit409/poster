import { Controller } from "@hotwired/stimulus"

// Suggests Meta's city locations. The ad is targeted by the chosen city's key,
// so typing anything else clears it.
export default class extends Controller {
  static targets = ["name", "key", "list", "note"]
  static values = { url: String }

  connect() {
    this.country = this.element.closest("form").querySelector("[data-city-search-country]")
    this.onCountryChange = () => this.clear()
    this.country.addEventListener("change", this.onCountryChange)
  }

  disconnect() {
    this.country.removeEventListener("change", this.onCountryChange)
    clearTimeout(this.timer)
  }

  search() {
    this.keyTarget.value = ""
    clearTimeout(this.timer)
    const query = this.nameTarget.value.trim()
    if (query.length < 2) {
      this.hide()
      return
    }
    this.timer = setTimeout(() => this.fetchCities(query), 300)
  }

  async fetchCities(query) {
    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set("country", this.country.value)
    url.searchParams.set("q", query)

    let cities
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" } })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)
      cities = await response.json()
    } catch (_error) {
      this.hide()
      this.noteTarget.textContent = "City search is not available right now. Try again, or target the whole country."
      return
    }
    if (query !== this.nameTarget.value.trim()) return

    this.show(cities)
  }

  show(cities) {
    this.listTarget.replaceChildren(...cities.map((city) => {
      const item = document.createElement("li")
      const button = document.createElement("button")
      button.type = "button"
      button.className = "block w-full px-3 py-2 text-left hover:bg-[#f3f6f4]"
      button.textContent = city.name
      button.addEventListener("click", () => this.choose(city))
      item.append(button)
      return item
    }))
    this.noteTarget.textContent = cities.length ? "Pick a city from the list." : "No city found with that name."
    this.listTarget.classList.toggle("hidden", cities.length === 0)
  }

  choose(city) {
    this.nameTarget.value = city.name
    this.keyTarget.value = city.key
    this.noteTarget.textContent = "City selected."
    this.hide()
  }

  clear() {
    this.nameTarget.value = ""
    this.keyTarget.value = ""
    this.hide()
  }

  hide() {
    this.listTarget.classList.add("hidden")
  }
}
