# Poster

Poster is a WhatsApp marketing workspace. You connect a number, keep the audience, launch an approved campaign, run ads that open a WhatsApp chat, and read and answer messages in Live Chat.

The signed-in workspace follows that order: Home, WhatsApp, Contacts, Templates, Campaigns, and Live Chat. Campaign creation is a guided path: choose a template, set the audience, review, then launch. It is a Rails monolith: Hotwire for the screens, PostgreSQL for the records, Sidekiq and Redis for the sends, and the WhatsApp Cloud API for the live calls. The product notes from the research sit in [WHATSAPP_CAMPAIGN_PLATFORM_RD.md](WHATSAPP_CAMPAIGN_PLATFORM_RD.md).

## What you can do

- Add a contact by hand from the Contacts page. First name and last name are separate fields. A phone number with a country code and an opt-in source are required. first_name, last_name, and number are built-in user attributes, and any custom attributes from Manage can be filled on the same form.
- Select contacts, tag them, keep them on lists, filter with the shared filter builder, import or export a CSV, and start a broadcast from a selection. Opted-out and blocked contacts are always left out of a send.
- Draft a template with a header, body, footer, and up to three buttons, and watch a phone preview while you type.
- Choose a template type: text, image, video, or document. Media types add a sample header file (an upload or a public link) and the preview shows it above the body. Location, carousel, and limited time offer are shown but not available yet. The type list follows the category, per Meta's rules (`TemplateTypeRules`): authentication templates are text only with no header or media, utility allows text, image, video, document, and location, and marketing also allows carousel and limited time offer.
- Submit it for review. In demo mode the decision comes back in a few seconds. In live mode Meta reviews it and the status webhook updates the workspace.
- Build a campaign from an approved template, Contacts, pasted numbers, or a CSV. Map each template variable to a user attribute such as {$first_name} or {$last_name}, or to a fixed fallback. Numbers that replied STOP, or that are blocked, are left out of the list and cannot be sent. Campaigns for image, video, and document templates need the media to send, as an upload or a public link. Images must be PNG or JPEG up to 5MB, videos MP4 or 3GP up to 16MB, documents PDF up to 100MB.
- Launch now or schedule it. Sidekiq sends one message at a time, under the Cloud API throughput, and the campaign page updates as delivery receipts arrive.
- Answer people in Live Chat with a text reply for 24 hours after their last message. Sent replies are stored with the thread. Live Chat does not send templates.
- See which Click-to-WhatsApp ad or post a person came from. Their contact gets the source WhatsApp ad and their WhatsApp profile name when it has none. Messaging from an ad never opts anyone in to marketing.

## Click-to-WhatsApp ads

Owners and admins find **Ads** in the sidebar. An ad is a Facebook and Instagram image ad whose button opens a WhatsApp chat with the workspace's number. Meta bills the client's own ad account; Poster adds no fee.

1. **Ad account** connects a Meta ad account and Facebook Page, after the client accepts Meta's advertising terms. Poster checks the account status, payment method, currency and minimum daily budget.
2. **Create ad** takes a name, image, headline, text, special ad category, country with an optional city and radius, age, gender, daily budget, end date, greeting and prefilled message. The campaign, ad set, creative and ad are all created paused.
3. The ad page shows the preview. **Publish** states the daily budget and end date before anything can spend.
4. The same page shows review status and rejections, results (conversations, spend, cost per conversation, impressions, reach, clicks) and the campaign settings. **Pause ad** stops it.

Each project has its own ads connection and ads. Like campaigns, they are for owners and managers; agents cannot see them or spend.

Running ads are paused before ads or WhatsApp are disconnected, when the number changes, before a project is deleted, and when the member who connected ads is removed, becomes an agent or deletes their login (another owner or manager then reconnects). If Meta cannot be told to pause, Poster says so and links to Ads Manager.

In a demo workspace the ad account, review and results are made up and nothing is sent to Meta. A review rejects text with “legal action”, “scam”, “you have won” or “guaranteed returns”.

Real ads stay hidden until `META_ADS_CONFIG_ID` is set, and need a live WhatsApp number. The seeded public demo login can never connect a real ad account. Do not set it in production before Meta has approved the ads permissions; [docs/meta-app-review-use-case.md](docs/meta-app-review-use-case.md) lists the order and what is still unconfirmed.

## Demo mode

A new workspace starts in demo mode, so you can use the product before a Meta app exists.

- Submitting a template sets it to pending, then approves it about three seconds later.
- If the body mentions “legal action”, “scam”, or “you have won”, or the template name contains `reject`, the demo review rejects it.
- Numbers ending in `0000` fail delivery. Every other number is marked delivered a couple of seconds after send.
- Live Chat has Sample ad lead and Sample username lead buttons. Each runs a made-up ad message through the same processing as a real webhook, and you can reply to it.
- Nothing is sent to WhatsApp while demo mode is on.
- WhatsApp account and phone number ids cannot be typed. They only come from Meta's signup.

Demo mode turns off when you connect with Meta under WhatsApp. That needs `whatsapp_business_messaging` and `whatsapp_business_management`.

## Run it

You need Ruby 3.2, PostgreSQL, and Redis.

```bash
bundle install
bin/rails db:prepare db:seed
bin/dev
```

`bin/dev` starts the web server on port **47291**, the Tailwind watcher, and a Sidekiq worker. Open [http://127.0.0.1:47291](http://127.0.0.1:47291).

Sign in to the seeded workspace:

- Email: `demo@marquee.test`
- Password: `password123`

If that login belongs to more than one project, Poster opens a project picker after sign-in, without the left workspace panel. Choose a bold project card to open that workspace, or create a new project from the same page. The left panel appears after a project is opened. A login with one project still goes straight to the dashboard.

After you seed the database, Evening restock ping is a draft. Open it and launch it to watch demo delivery, including one failed number.

PostgreSQL and Redis have to be running. On this machine:

```bash
sudo pg_ctlcluster 16 main start
redis-server --daemonize yes
```

## Connect Meta for real

1. Create a Meta app with the WhatsApp use case and finish business verification.
2. Create a Facebook Login for Business configuration for Embedded Signup. Set `META_APP_ID`, `META_APP_SECRET`, and `META_EMBEDDED_SIGNUP_CONFIG_ID`.
3. In the Meta app, set the webhook callback to `https://your-host/webhooks/meta` and set the verify token to the same value as `META_VERIFY_TOKEN`.
4. Subscribe to `message_template_status_update`, `messages`, `account_update`, `phone_number_name_update`, and `business_username_updates`.
5. A business opens Connection and chooses Connect with Meta. Embedded Signup returns a code, and Poster exchanges it, subscribes to the WhatsApp account, and registers the phone number.

Demo mode can still store a token for rehearsal. It does not call Meta.

For ads, create a second Facebook Login for Business configuration, set `META_ADS_CONFIG_ID`, and set the app's deauthorize callback to `https://your-host/webhooks/deauthorize` and its data deletion URL to `https://your-host/webhooks/data_deletion`. Sidekiq reads review status and results on a schedule, so the worker must be running.

The Profile page shows the business profile customers see on WhatsApp. Editable items have a pencil or a Change photo control. Empty fields show a prompt such as Add address. The phone number is read-only. Click the picture, display name, username, or any row to edit it. Demo mode keeps those edits in this workspace. Live mode writes them through Meta. Display name approval arrives on the `phone_number_name_update` webhook, and Poster then re-registers the number. Username status arrives on `business_username_updates`, including a Meta revocation. Official Business Accounts cannot change the display name here; Meta support has to do that.

The WhatsApp page shows whether the workspace is connected. A connected workspace lists the WhatsApp Business account id, phone number id, the number customers see, the business name, and whether the webhook subscription is in place, and it offers Disconnect instead of Connect. A workspace that is not connected offers Connect with Meta. If Meta refuses a step (the code exchange, the webhook subscription, or the phone number registration), the page stays on Connect and names the step and Meta's reason.

### "Viewer cannot access the provided Paid Message Account"

Meta bills every send to a [Messaging account](https://developers.facebook.com/documentation/business-messaging/whatsapp/account-model-evolution/messaging/), which also holds the templates, and picks it from the access token and phone number. One number can have several. When Meta picks one the token cannot use, it refuses the send with error 10. Poster then sends once more with `messaging_account_id` set to the connected account. If Meta refuses that too, the error names the account: check who can use it in Meta Business Suite under Settings, Accounts, Messaging accounts.

### People without a phone number

WhatsApp users with a username may not share their number. Meta then leaves `from` out of the webhook and sends only `from_user_id`, a [business-scoped user id](https://developers.facebook.com/documentation/business-messaging/whatsapp/business-scoped-user-ids) (BSUID) such as `US.13491208655302741918`. Poster keeps contacts, consent, STOP, erasure, and Live Chat replies by that id, and adds the number to the same contact when Meta later sends it. Replies go to `recipient` instead of `to`. Campaigns still need a phone number, so these contacts are left out of them.

An ad lead arrives as a `referral` object on the message. The message, the contact, and the ad record are saved together. To erase one person, run `bin/rails "privacy:erase_phone[USER_ID,NUMBER_OR_BSUID]"`.

### Template submission errors

Submitting a template for review calls Meta straight away. When Meta accepts it the template is pending the moment the page reloads. When Meta refuses it the template stays a draft and the template page keeps showing Meta's reason, error code, subcode, and trace id until the next successful submission. An expired token asks you to reconnect.

### Uploaded media

Template samples and campaign media can be uploaded and are stored with Active Storage. On Render the web service keeps them on a persistent disk (`ACTIVE_STORAGE_ROOT`). Meta downloads uploaded campaign media from the web service, so set `APP_HOST` to its public hostname on both the web service and the worker (the web service falls back to `RENDER_EXTERNAL_HOSTNAME`). When a template is submitted live, the sample is sent to Meta's resumable upload API, which needs `META_APP_ID`.

Template sends go to `POST /{phone-number-id}/messages` on Graph `v26.0`. Marketing-only features of the Marketing Messages API are not wired up yet.

## Tests

```bash
bundle exec rspec
```

## Deploy on Render

`render.yaml` is a Render Blueprint. In the [Render dashboard](https://dashboard.render.com), choose **New → Blueprint**, connect this repository, and apply it. Render creates:

| Resource | Plan | Role |
| --- | --- | --- |
| `meta-messaging-db` | Basic Postgres | App database. Stays up so workspaces are not wiped after 30 days. |
| `meta-messaging-redis` | Starter | Sidekiq and Action Cable. Keeps queued sends across restarts. |
| `meta-messaging-platform` | Starter | Puma. Stays awake so Meta can deliver webhooks. |
| `meta-messaging-worker` | Starter | Sidekiq. Sends campaigns and processes webhooks. |
| `meta-messaging-retention` | Starter | Daily purge of old webhook events, inbound messages, ad details, and old recipients. |

Sidekiq reads `SIDEKIQ_CONCURRENCY` (default 5) and the database pool is sized to the larger of that and `RAILS_MAX_THREADS`, so every worker thread has a connection. The worker polls the scheduled set every second or so, which keeps the "three seconds" demo review close to three seconds.

The first deploy migrates and seeds the demo workspace (`demo@marquee.test` / `password123`). The health check is `/up`.

`bundle install` prints a Tailwind note that says to pin `tailwindcss-rails` to `~> 3.3.1`. Ignore that note. This app is already on Tailwind v4, and that pin would break the stylesheet.

You do not need a shell or a local machine to set `SECRET_KEY_BASE`. A blank value makes Rails abort the build. The app fills one in when the variable is missing. Sign-in cookies reset if the service restarts before you set your own. To keep them stable, open the web service in the Render dashboard, go to **Environment**, and set `SECRET_KEY_BASE` to any long random string. The free plan has no shell, and this field does not need one.

After the services are up, open the web service URL, sign in, and use Connection when you want live WhatsApp sends. Add `META_APP_SECRET` on the web service before Meta starts posting webhooks. Webhook URL: `https://<your-service>.onrender.com/webhooks/meta`.

The blueprint generates the Active Record encryption keys on the web service and copies them to the worker. Leave those in place after a WhatsApp token has been saved. `SECRET_KEY_BASE` can stay blank; the app supplies one when Render does not.

`SUPPORT_EMAIL` defaults to mrigank.nehra@novacapitaaldxb.com. That address is who a business emails to ask for deletion. Signup currently does not send a confirmation email, and a new workspace can sign in without confirming. Password reset and unlock mail still use `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, and `SMTP_PASSWORD` when those are set. `RETENTION_WEBHOOK_DAYS` defaults to 30 and covers webhook events and inbound replies. `RETENTION_RECIPIENT_DAYS` defaults to 180. `RETENTION_AD_REFERRAL_DAYS` defaults to 180 and covers which ad or post a person came from. Marketing campaigns saved before opt-in tracking have no consent rows, so they need a new opt-in before they can launch.


### If jobs seem stuck on Render

Template reviews in demo mode, campaign sends, delivery receipts, and webhook processing all run on the `meta-messaging-worker` service. Open it in the Render dashboard and check that it is **Live** and that its logs show `Sidekiq ... starting` followed by jobs being processed. A worker that is redeploying, crash looping, or suspended leaves everything it should run waiting in Redis. The web service and the worker must show the same `REDIS_URL` and `DATABASE_URL` (the blueprint wires both to the same key-value store and database), and the worker needs `APP_HOST` set to the web service's public hostname when campaigns send media.
