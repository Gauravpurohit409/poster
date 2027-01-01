# Meta App Review use case

Poster is a workspace a business uses to talk to its customers on WhatsApp and to run the ads that start those chats. Each business connects its own WhatsApp number, and for ads its own Meta ad account and Facebook Page.

It does two things:

1. **Send approved templates.** The business uploads phone numbers only for people who opted in, and Poster sends the approved template to that list. People opt out of marketing by replying STOP (or stop all, unsubscribe, cancel, end, quit, or opt out) and are not sent further templates until they reply START.
2. **Run Click-to-WhatsApp ads.** The business creates an image ad for Facebook and Instagram whose button opens a WhatsApp chat with its number, previews it, publishes it, pauses it, and reads its results.

When a person messages the business, including by tapping one of these ads, Poster shows the message in Live Chat with the ad or post they came from. A teammate can answer with a free-form text reply for 24 hours after the person's last message. After that the reply box closes, and Live Chat does not send templates. Opting out of marketing does not stop the business answering someone who writes to it.

For each inbound message Poster stores the text, the sender's phone number when WhatsApp shares it, their business-scoped user id, their profile name and username, and, for ad leads, the ad or post id, headline, and click id. Messaging the business does not opt the person in to marketing.

Poster charges nothing for ads. Meta bills the business's ad account. Poster holds no ad balance and adds no markup.

## Permissions

WhatsApp, requested through the Embedded Signup configuration (`META_EMBEDDED_SIGNUP_CONFIG_ID`):

- `whatsapp_business_management`: read the WhatsApp Business account a client connects, submit message templates, and subscribe the app to that account's webhooks.
- `whatsapp_business_messaging`: register the client's phone number, send the approved template to the opted-in list, receive messages people send to the business, and send replies inside the 24-hour window.

Ads, requested through a second configuration (`META_ADS_CONFIG_ID`), only when a client chooses to connect ads:

- `ads_management`: upload the ad image, create the campaign, ad set, creative and ad the client filled in, publish them and pause them.
- `ads_read`: show the ad preview, review status, and the results (impressions, reach, clicks, conversations started, amount spent).
- `pages_show_list`: let the client pick which of their Facebook Pages the ad runs from.
- `pages_read_engagement`: read that Page's name and linked Instagram account.
- `pages_manage_ads`: create an ad that is published in the name of that Page.

`business_management` is not requested today. Whether Meta requires it for this use case is still to be confirmed with a real ads connection (see below).

## How the client's data is handled

- The ads access token is encrypted at rest and used only for the project that connected it.
- A business sees only its own ad account, ads, spend and campaign settings.
- The client accepts Meta's Self-Serve Ad Terms, Commercial Terms and Advertising Standards before connecting.
- Each ad's page shows its campaign settings in Meta's terms, the Meta ids, the amount spent, and that Poster's fee is none.
- Only a project's owners and managers can connect or spend.
- Disconnecting ads, disconnecting WhatsApp, changing the number, deleting the project, and removing or demoting the member who connected ads pause running ads first. If pausing fails, Poster says so and links to Ads Manager.

## App Dashboard settings

| Setting | Value |
| --- | --- |
| Deauthorize callback URL | `https://<host>/webhooks/deauthorize` |
| Data deletion request URL | `https://<host>/webhooks/data_deletion` |
| Privacy policy URL | `https://<host>/privacy` |
| Terms of service URL | `https://<host>/terms` |
| Webhook callback URL | `https://<host>/webhooks/meta` |

## Screencast

Record with a live WhatsApp workspace and a real ad account:

1. Sign in and open **Ads**, then **Ad account**.
2. Tick Meta's terms and choose **Connect with Meta**. Show the Meta window: the permissions, the ad account and the Page.
3. Show the connected account: name, Page, Instagram account, currency and payment method.
4. Choose **Create ad**. Fill in the image, headline, text, category, location, age, gender, daily budget, end date, greeting and prefilled message.
5. Show Meta's preview.
6. Choose **Publish**, show the confirmation with the budget and end date, and publish.
7. Show the review status, then **Pause ad**.
8. Show the results on an ad that has delivered: impressions, reach, clicks, conversations, amount spent and cost per conversation, with the campaign settings below.

A demo workspace shows the same screens with made-up numbers. Do not submit a demo recording.

## Order before offering ads to clients

1. Verify Poster's business portfolio.
2. Confirm the Marketing API use case can be added to the existing app without putting the WhatsApp approval at risk.
3. Create the ads configuration (Embedded Signup v4, Click-to-WhatsApp) and set `META_ADS_CONFIG_ID` on a test deployment only.
4. With a test ad account, Page and connected number: connect, create a paused ad, and confirm the items under "Not yet confirmed". A paused ad spends nothing.
5. Submit the permissions for advanced access with the screencast.
6. Get Marketing API full access. It needs 500 successful calls in 15 days with under 15% errors.
7. Only then set `META_ADS_CONFIG_ID` in production.

## Not yet confirmed with a real Meta account

- Whether a client who already connected WhatsApp can run the Click-to-WhatsApp signup, and whether it keeps the same phone number. Poster refuses a signup that reports a different number. If it cannot serve connected clients, point `META_ADS_CONFIG_ID` at a plain Facebook Login for Business configuration: Poster then lists the ad accounts and Pages itself.
- How long the token lasts. Poster reads the expiry from `debug_token` and asks the client to reconnect.
- Whether `business_management` is needed.
- Whether reading a Page's Instagram account needs `instagram_basic`. Without access, ads still run on Facebook.
