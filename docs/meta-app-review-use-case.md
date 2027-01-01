# Meta App Review use case

Marquee is a desk a business uses to send WhatsApp template messages that Meta has already approved. The business uploads phone numbers only for people who opted in, and the desk sends the approved template to that list.

People opt out of marketing by replying STOP (or stop all, unsubscribe, cancel, end, quit, or opt out). The desk then does not send that person further marketing templates until they reply START.

When a person messages the business, including by tapping a Click-to-WhatsApp ad, the desk shows the message in Live Chat with the ad or post they came from. A teammate can answer with a free-form text reply for 24 hours after the person's last message. After that the reply box closes, and Live Chat does not send templates. Opting out of marketing does not stop the business answering someone who writes to it.

For each inbound message the desk stores the text, the sender's phone number when WhatsApp shares it, their business-scoped user id, their profile name and username, and, for ad leads, the ad or post id, headline, and click id. Messaging the business does not opt the person in to marketing.

Permissions used:

- `whatsapp_business_management` — read the WhatsApp Business account a client connects with Embedded Signup, submit message templates, and subscribe the app to that account's webhooks.
- `whatsapp_business_messaging` — register the client's phone number, send the approved template to the opted-in list, receive messages people send to the business, and send replies inside the 24-hour window.

`business_management` is not requested.
