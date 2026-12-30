import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "rows", "template", "row", "field", "op", "value", "key" ]
  static values = { tags: Array, lists: Array, filters: Array }

  connect() {
    const existing = this.filtersValue.length ? this.filtersValue : [ {} ]
    existing.forEach((filter) => this.addRow(filter))
  }

  add() {
    this.addRow({})
  }

  addRow(filter) {
    const node = this.templateTarget.content.firstElementChild.cloneNode(true)
    this.rowsTarget.appendChild(node)
    const field = node.querySelector("[data-contact-filter-target='field']")
    field.value = filter.field || "tags"
    this.refreshRow({ currentTarget: field })
    const op = node.querySelector("[data-contact-filter-target='op']")
    if (filter.op) op.value = filter.op
    const value = node.querySelector("[data-contact-filter-target='value']")
    const key = node.querySelector("[data-contact-filter-target='key']")
    if (filter.value != null) value.value = filter.value
    if (filter.key) key.value = filter.key
  }

  remove(event) {
    event.currentTarget.closest("[data-contact-filter-target='row']")?.remove()
    if (this.rowTargets.length === 0) this.addRow({})
  }

  refreshRow(event) {
    const row = event.currentTarget.closest("[data-contact-filter-target='row']")
    const field = row.querySelector("[data-contact-filter-target='field']").value
    const op = row.querySelector("[data-contact-filter-target='op']")
    const value = row.querySelector("[data-contact-filter-target='value']")
    const key = row.querySelector("[data-contact-filter-target='key']")
    op.innerHTML = ""
    this.opsFor(field).forEach(([ optionValue, label ]) => {
      const option = document.createElement("option")
      option.value = optionValue
      option.textContent = label
      op.appendChild(option)
    })

    key.classList.toggle("hidden", field !== "attribute")
    if (field === "opted_in" || field === "blocked") {
      value.outerHTML = `<select class="${value.className}" data-contact-filter-target="value"><option value="true">Yes</option><option value="false">No</option></select>`
    } else if (field === "list") {
      const select = document.createElement("select")
      select.className = value.className
      select.dataset.contactFilterTarget = "value"
      this.listsValue.forEach((list) => {
        const option = document.createElement("option")
        option.value = list.id
        option.textContent = list.name
        select.appendChild(option)
      })
      value.replaceWith(select)
    } else if (value.tagName === "SELECT") {
      const input = document.createElement("input")
      input.className = value.className
      input.dataset.contactFilterTarget = "value"
      input.type = field.includes("_at") ? "date" : "text"
      value.replaceWith(input)
    } else {
      value.type = field.includes("_at") ? "date" : "text"
    }
  }

  apply(event) {
    event.preventDefault()
    const filters = this.rowTargets.map((row) => ({
      field: row.querySelector("[data-contact-filter-target='field']").value,
      op: row.querySelector("[data-contact-filter-target='op']").value,
      value: row.querySelector("[data-contact-filter-target='value']").value,
      key: row.querySelector("[data-contact-filter-target='key']").value
    })).filter((row) => row.field && (row.value || row.key))

    const url = new URL(window.location.href)
    url.searchParams.set("filters", JSON.stringify(filters))
    url.searchParams.delete("page")
    window.location.assign(url.toString())
  }

  discard() {
    const url = new URL(window.location.href)
    url.searchParams.delete("filters")
    window.location.assign(url.toString())
  }

  opsFor(field) {
    if (field === "tags" || field === "list") return [ [ "includes", "includes" ], [ "excludes", "excludes" ] ]
    if (field === "created_at" || field === "last_seen_at") return [ [ "on", "on" ], [ "before", "before" ], [ "after", "after" ] ]
    return [ [ "eq", "is" ] ]
  }
}
