import { Controller } from "@hotwired/stimulus"

const SDK_URL = "https://connect.facebook.net/en_US/sdk.js"
const SDK_ELEMENT_ID = "facebook-jssdk"

// Embedded Signup reports the chosen assets in a window message. A plain Facebook
// Login for Business configuration sends none, so the code alone is submitted
// once this wait passes and the server reads the assets itself.
const ASSETS_WAIT_MS = 3000

export function metaOrigin(origin) {
  return /^https:\/\/([a-z0-9-]+\.)*facebook\.com$/.test(origin)
}

export default class extends Controller {
  static targets = ["button", "status", "form", "terms", "code", "phoneNumberId", "adAccountIds", "pageIds"]
  static values = {
    appId: String,
    configId: String,
    version: { type: String, default: "v26.0" }
  }

  connect() {
    this.reset()
    this.onMetaMessage = (event) => this.receive(event)
    window.addEventListener("message", this.onMetaMessage)
    this.prepareSdk().catch(() => {})
  }

  disconnect() {
    window.removeEventListener("message", this.onMetaMessage)
    this.clearWait()
  }

  start() {
    if (!this.termsTarget.checked) {
      this.report("Accept Meta's advertising terms first.", { error: true })
      return Promise.resolve()
    }
    this.reset()
    this.report("Opening the Meta signup window…")

    return this.prepareSdk().then(() => {
      window.FB.login((response) => this.loginFinished(response), {
        config_id: this.configIdValue,
        response_type: "code",
        override_default_response_type: true,
        extras: { setup: {} }
      })
    }).catch(() => {
      this.report("Could not load the Facebook signup window", { error: true })
    })
  }

  loginFinished(response) {
    const code = response && response.authResponse && response.authResponse.code
    if (!code) {
      this.report("The Meta signup was closed before it finished. Choose Connect with Meta to try again.", { error: true })
      return
    }

    this.code = code
    if (this.assets) {
      this.submit()
      return
    }
    this.report("Waiting for Meta to finish the signup…")
    this.waitTimer = setTimeout(() => this.submit(), ASSETS_WAIT_MS)
    if (this.waitTimer && this.waitTimer.unref) this.waitTimer.unref()
  }

  receive(event) {
    if (!metaOrigin(event.origin)) return

    let data
    try {
      data = JSON.parse(event.data)
    } catch (_error) {
      return
    }
    if (!data || data.type !== "WA_EMBEDDED_SIGNUP") return

    const name = String(data.event || "")
    if (name === "CANCEL" || name === "ERROR") {
      this.reset()
      this.report("The Meta signup did not finish. Choose Connect with Meta to try again.", { error: true })
      return
    }
    if (!name.startsWith("FINISH")) return

    this.assets = data.data || {}
    if (this.code) this.submit()
  }

  submit() {
    if (this.submitted) return

    this.submitted = true
    this.clearWait()
    const assets = this.assets || {}
    this.codeTarget.value = this.code
    this.phoneNumberIdTarget.value = assets.phone_number_id || ""
    this.adAccountIdsTarget.value = [].concat(assets.ad_account_ids || []).join(",")
    this.pageIdsTarget.value = [].concat(assets.page_ids || []).join(",")
    this.report("Connecting your ad account…")
    this.formTarget.submit()
  }

  reset() {
    this.clearWait()
    this.code = null
    this.assets = null
    this.submitted = false
  }

  clearWait() {
    if (this.waitTimer) clearTimeout(this.waitTimer)
    this.waitTimer = null
  }

  report(message, { error = false } = {}) {
    if (!this.hasStatusTarget) return

    this.statusTarget.textContent = message
    this.statusTarget.classList.remove("hidden")
    this.statusTarget.classList.toggle("text-[#9f2d2d]", error)
  }

  prepareSdk() {
    if (this.sdkReady) return this.sdkReady

    this.sdkReady = new Promise((resolve, reject) => {
      const boot = () => {
        window.FB.init({ appId: this.appIdValue, autoLogAppEvents: true, xfbml: false, version: this.versionValue })
        resolve()
      }

      if (window.FB) {
        boot()
        return
      }

      window.fbAsyncInit = boot
      if (document.getElementById(SDK_ELEMENT_ID)) return

      const script = document.createElement("script")
      script.id = SDK_ELEMENT_ID
      script.async = true
      script.defer = true
      script.crossOrigin = "anonymous"
      script.src = SDK_URL
      script.onerror = () => reject(new Error("Facebook SDK failed to load"))
      document.head.appendChild(script)
    })

    return this.sdkReady
  }
}
