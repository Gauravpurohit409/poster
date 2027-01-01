import assert from "node:assert/strict"
import { afterEach, beforeEach, describe, it, mock } from "node:test"

const { default: AdsSignupController, metaOrigin } = await import(
  "../../app/javascript/controllers/ads_signup_controller.js"
)

let listeners
let logins

function installDom() {
  listeners = []
  logins = []
  globalThis.window = {
    addEventListener(type, handler) {
      listeners.push([ type, handler ])
    },
    removeEventListener() {},
    FB: {
      init() {},
      login(callback, options) {
        logins.push({ callback, options })
      }
    }
  }
}

function field() {
  return { value: "", checked: true, textContent: "", classList: { remove() {}, toggle() {} } }
}

function build({ accepted = true } = {}) {
  const instance = new AdsSignupController()
  const form = { submits: 0, submit() { this.submits += 1 } }
  instance.appIdValue = "1234567890"
  instance.configIdValue = "ads-config"
  instance.versionValue = "v26.0"
  instance.termsTarget = { checked: accepted }
  instance.statusTarget = field()
  instance.hasStatusTarget = true
  instance.formTarget = form
  instance.codeTarget = field()
  instance.phoneNumberIdTarget = field()
  instance.adAccountIdsTarget = field()
  instance.pageIdsTarget = field()
  instance.connect()
  return instance
}

function post(origin, payload) {
  for (const [ type, handler ] of listeners) {
    if (type === "message") handler({ origin, data: JSON.stringify(payload) })
  }
}

const finish = {
  type: "WA_EMBEDDED_SIGNUP",
  event: "FINISH",
  data: { phone_number_id: "222", ad_account_ids: [ "11", "12" ], page_ids: [ "33" ] }
}
const answered = { authResponse: { code: "the-code" } }

describe("ads signup controller", () => {
  beforeEach(() => {
    mock.timers.enable({ apis: [ "setTimeout" ] })
    installDom()
  })

  afterEach(() => mock.timers.reset())

  it("only trusts facebook.com origins", () => {
    assert.equal(metaOrigin("https://www.facebook.com"), true)
    assert.equal(metaOrigin("https://web.facebook.com"), true)
    assert.equal(metaOrigin("https://evilfacebook.com"), false)
    assert.equal(metaOrigin("https://facebook.com.example.net"), false)
    assert.equal(metaOrigin("http://www.facebook.com"), false)
  })

  it("asks for the terms before opening Meta", async () => {
    const instance = build({ accepted: false })

    await instance.start()

    assert.equal(logins.length, 0)
    assert.match(instance.statusTarget.textContent, /advertising terms/)
  })

  it("sends the code and chosen assets together, once", async () => {
    const instance = build()
    await instance.start()
    assert.equal(logins[0].options.config_id, "ads-config")

    post("https://www.facebook.com", finish)
    logins[0].callback(answered)
    post("https://www.facebook.com", finish)
    mock.timers.tick(10_000)

    assert.equal(instance.formTarget.submits, 1)
    assert.equal(instance.codeTarget.value, "the-code")
    assert.equal(instance.phoneNumberIdTarget.value, "222")
    assert.equal(instance.adAccountIdsTarget.value, "11,12")
    assert.equal(instance.pageIdsTarget.value, "33")
  })

  it("sends the code alone when no assets arrive", async () => {
    const instance = build()
    await instance.start()

    logins[0].callback(answered)
    assert.equal(instance.formTarget.submits, 0)
    mock.timers.tick(3000)

    assert.equal(instance.formTarget.submits, 1)
    assert.equal(instance.adAccountIdsTarget.value, "")
  })

  it("ignores assets from another origin", async () => {
    const instance = build()
    await instance.start()

    post("https://attacker.example", finish)
    logins[0].callback(answered)
    mock.timers.tick(3000)

    assert.equal(instance.phoneNumberIdTarget.value, "")
  })

  it("submits nothing after a cancel or a closed window", async () => {
    const instance = build()
    await instance.start()

    post("https://www.facebook.com", { type: "WA_EMBEDDED_SIGNUP", event: "CANCEL" })
    logins[0].callback({})
    mock.timers.tick(10_000)

    assert.equal(instance.formTarget.submits, 0)
    assert.match(instance.statusTarget.textContent, /closed before it finished/)
  })
})
