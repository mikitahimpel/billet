# Ourio privacy policy

> Draft for the first App Store release. Not legal advice: have it read by someone qualified, fill in the controller's name and address (open questions: docs/release-checklist.md B6), and host it at a public URL before submitting. It follows what the code collects as of this branch; `docs/privacy.md` is the policy of the TestFlight test version.

Last updated: 2026-12-30

Provider: Mikita Himpel, Kamionkowska 9, apt. 97, 03-805 Warsaw, Poland. Country: Poland. Contact: support@ourio.app.

Ourio is a private app for two people to send each other drawings and photos. This policy covers Ourio on the App Store. The app has no ads and no third-party analytics; the website ourio.app has its own analytics, described under "This website".

## What the app handles
- **Your account:** the app creates an anonymous account with a key kept in your iCloud Keychain. There is no password. You can also link your Apple ID to the account (Settings > Account > Sign in with Apple). This is optional and nothing in the app needs it. When you link, Apple gives us a private identifier for you, the same each time you use Ourio, and we keep it with your account. Signing back in with Apple on a phone that has lost its key is not available yet. We ask Apple for no name and no email address, and we keep none that arrives with it, and we don't keep Apple's tokens. If you never link, we receive nothing from your Apple Account. We never see your name or email address.
- **Pairing:** an invite code, valid for 24 hours, links your account to your partner's. We keep only a one-way hash of the code, never the code itself. A pair is exactly two accounts.
- **Devices and sessions:** a random device ID, and a session that keeps you signed in. We keep only a one-way hash of the session token.
- **Notes:** the drawings and photos you send to your partner, with who sent them and when.
- **Onboarding answers:** when you first open the app, a few questions you can each skip: your age range (never your date of birth), how we should talk about you, the name your partner calls you, and what you want to do together. We store your answers, and which questions you skipped, with your account. They shape what the app shows you, and we count across everyone how often each answer is chosen. What you type (the name) is never part of those counts. If you are under 13, the app stops there and your answer is never sent. The day your story started stays on your phone.
- **Pick tonight:** each partner's latest swipe on each film or show in the last 24 hours: which title (its name and poster), the choice (not tonight, seen it or want to) and when. A title you both want is a match, and your partner gets a notification that names it.
- **Who knows who:** for each day's round, which questions it asked, who it was about, and the option each partner picked for each question, with when. Neither of you sees the other's picks until you have both answered every question. We also keep each week's score. When one of you finishes their part, the other gets a notification that names no answer.
- **The cat school:** which tricks your pair's cat knows, how many stars each has and which of you taught it first; and the last routine each of you sent, as the tricks in it and whether the cat did each. No text. Your partner sees all of it.
- **Push token:** an Apple identifier used to notify your device, if you allow notifications. The Drawing widget has a token of its own while it is on your Lock Screen or Home Screen; your partner's app is told only whether you have one (yes or no), so it can say a drawing will reach your Lock Screen.
- **Usage counts:** how many times each account did a set of named things in the app on a given day, and when it first did each that day, with the app version and iOS version the app reported that day (the same two the usage events below carry). The things are: made an invite, paired, sent a note, opened the app, left it after under a minute, one to three minutes, three to ten minutes or longer (one of those four, never the exact time), added a widget, watched or skipped the opening; petted, fed, played with or called the cat, saw a trick or its temperament, taught it a trick or sent a routine of tricks to your partner, chose a cat; opened a note from the widget or in the app; decorated the room (placed, moved or put away a piece); which of the app's rooms was opened; opened the shop, looked at or bought an item, saw an offer, bought a bundle, took a purchase back, took the free gift of the day, bought something for your partner (never the note); saw the streak or reached one of its badges (which day's badge); tapped a widget button; opened Pick tonight, got a match there or planned one (never which film or show); started or finished a game (which game, such as the laser dot, Draw and guess, Who knows who or a puzzle; never a score, a drawing, a word or an answer); opened the profile; shared an invite link (through Messages, as a copy or another way), opened an invite link in the app or right after installing it; added or removed a widget (which size, and which of the app's widgets); got or opened a notification (which kind); saw the Ourio Plus offer, started buying it, bought it or saw the purchase not go through (which plan, and why from a short list: cancelled, waiting for approval, not verified, failed); reacted to your partner's note (which reaction); ended your pair or had your partner end it (by unpairing, blocking or deleting their account); which onboarding questions were seen, answered or skipped (never the answer), and whether onboarding stopped because you are under 13. Some of these carry which thing it was (which cat, which shop item or bundle and its price in stamps, which toy, trick or room piece, which widget) as the name of something the app ships, never anything you typed. This is counting only: it never includes what a note says or shows, your name or anything you write, and nothing is sent to anyone else. We use it to see whether the app is working for couples and which parts of it people use. Which things are chosen is also kept as a daily total that is not linked to any account.
- **First launch:** the first time the app opens after it is installed, before any account exists, it sends us once: a random number made for this report alone, whether it was opened from an invite link, another link to Ourio or neither, the campaign name in that link if it had one, the country of your App Store, and the app and iOS version. The random number only stops a resent report from counting twice; it is not your device ID, and none of this is linked to your account or to anything else we hold, so we cannot tell which report was yours. We don't use the advertising identifier, don't ask to track you and don't fingerprint your phone. We use it to count installs and to see how many become accounts and pairs.
- **Invite link page:** when a browser opens an invite link's web page, we add one to a daily total of such openings. Nothing else is kept: not the code, the address or the browser.
- **App version and system:** each request from the app says which version of Billet it is and which iOS version it runs on (for example "1.2.0, iOS 26.1"). It says nothing about you or your phone beyond that. We use it to see whether a version works, and to show a new variant only to versions that have it.
- **Test variants:** to compare two versions of a screen, each pair is placed in one version. Both partners always get the same one. We keep which version each pair was given.

We don't ask for your contacts or location. The app has no ads, and no third-party analytics or tracking: the usage counts above are kept on our own backend only, which runs on Cloudflare. Crash reports are the one exception, below.

## Where it goes
Everything above is stored on our backend, which runs on Cloudflare.

- **Notes are stored.** The drawing (as strokes and as an image) or photo you send is kept in your pair's private storage so that your partner, and you, can see the history and a new device can catch up. Photos and images are kept in a private storage area reachable only by the two accounts in the pair. Notes are kept for as long as the pair exists. There is no automatic expiry.
- **Accounts and pairing data** (account identifier, devices, hashed sessions, hashed invite codes, the link between the two partners, push tokens, onboarding answers) are kept as long as the account exists.
- **Pick tonight swipes** are kept for 24 hours. Older ones are deleted the next time either of you swipes, and all of them are deleted when the pair ends. To suggest titles, our backend asks The Movie Database (TMDB) for titles like the ones on your list, by their TMDB numbers only, never with your account or your partner's.
- **Ourio Plus**, when you subscribe: which account pays, the plan, Apple's transaction numbers, when each period was bought and ends, whether it renews, a payment grace period or a refund, and which parcel either of you opened as what. They are kept as long as the paying account exists and deleted with it. Your partner sees only that the pair has Plus, never your plan, dates, renewal or refund. Deleting your account does not cancel the subscription with Apple: cancel it in your Apple Account's Subscriptions.
- **Usage counts and test variants:** the usage counts are kept in our own storage on Cloudflare (Basin, in Cloudflare R2), one entry per thing done. An entry holds its name, which thing it was when there is one (and a price in stamps for a purchase), the day and time, the app version and the iOS version, a one-way hash of your pair, and a random ID made for your account for this purpose alone. That ID is never your account ID, your Apple identifier, your email or your network address, and is never sent to the app. The test variants of your pair are kept with your account. Neither is removed when you unpair. When you delete your account, we delete the random ID with it: the entries stay only as anonymous counts that can no longer be tied to you or anyone. We keep these entries for as long as Ourio is offered, to compare how the app is used over time. They are not shared with anyone else.
- **Usage event numbers:** each usage event the app sends carries a random number made for that event alone, so an event sent twice (when the phone did not hear our answer) counts once. The number is kept with the event's entry above. It says nothing about what the event was.
- **Switching it off:** we can switch these usage counts off for everyone at once; the app then stops recording them and deletes the ones it was waiting to send.
- **Abuse protection:** to limit abuse we count requests per minute against a one-way hash of the caller's network address. The address itself is not stored, and counters older than a minute are removed as new requests arrive.
- **Crash reports:** when the app crashes, freezes, starts very slowly or is stopped by iOS, or when our backend fails on a request, a report goes to Sentry (Functional Software, Inc.), which processes it for us and stores it in its EU region, in Germany. A report from the app holds where in the app's code it went wrong, the phone model, the iOS version and the app version. A report from our backend holds where in its code it went wrong, the kind of request (never its web address or contents) and a reference to that request in our own logs. Both hold the IP address of the phone the report or the failed request came from, and Sentry works out a coarse location from it (country, region and city, never a precise position). Neither holds your account, your pair, your device ID, your name, anything you drew, wrote or typed, or a picture of the screen, so a report is never joined to who you are. Sentry deletes reports after at most 90 days, and they are not used for anything but fixing the app.
- **Logs:** our server logs record the type of request, whether it succeeded and how long it took, with a pseudonymous reference to the account and couple so one request can be followed. They don't contain note content, tokens, codes, emails, account ids or addresses, and are kept for 7 days.

Notifications are sent through Apple Push Notification service. Apple may share crash reports and usage data with us, as described in its own terms.

We don't sell your data or use it for advertising, and we don't use your drawings or photos to train AI.

## Your data on your device
The app keeps your session, device ID and recent notes on your device to show them. Deleting the app removes these from your device, but not from our backend.

## Questions and deletion
You can unpair at any time in Settings, which deletes the room you shared, and delete your account there too (Settings > Delete account): that removes your account and the notes and photos you sent from our backend, and your partner is unpaired. If you linked your Apple ID, the app asks Apple to confirm once more and sends us a one-time code, and we use it to revoke Ourio's access to your Apple ID at Apple before the link is deleted with the rest of the account. A report you or your partner sent us about the other is kept after either account is deleted, so we can still act on it. To ask about your data, or to have a report deleted, email support@ourio.app.

## Children
The app asks your age range on first launch. If you are under 13, the app stops there, your answer is never sent and no account data is kept for you.

## This website: analytics and cookies
This section is about ourio.app only. The app sends nothing to these services.
- **Our own count:** when our server sends a page, or a tap on an App Store button passes through it, it records which page, the referring website's name only (google.com), the campaign tags in the page's address, the country Cloudflare places the request in, and the kind of device (iPhone, Android or computer). Nothing is stored on the device and no script runs for it; no IP address, browser name or ID is kept, so two visits can't be joined to each other or to a person. Browsers that send Do Not Track or Global Privacy Control are not counted.
- **Umami**, self-hosted at stats.itsnexis.com, counts page views, the referring page and clicks on the App Store buttons. No cookies, and IP addresses are not stored.
- **Google Analytics** shows where visitors come from and which pages lead to the App Store. It sets the cookies `_ga` and `_ga_*` (a random visitor ID, up to two years). Advertising features, Google signals and data sharing with Google are off; Google keeps the data for 14 months.
- Google Analytics is not loaded at all for browsers set to a time zone in the EEA, the UK or Switzerland, or that send Global Privacy Control. Those visits are counted by Umami alone and no cookie is set.
- Opening any page with `?notrack=1` turns both off in that browser (`?notrack=0` turns them back on).

## The couple quiz on this website

Published only once the quiz opens (`WEB_FLOWS_API` set when the site is built); the page's text is
`apps/landing/src/components/quiz-legal.astro`.

- The quiz asks your age range. Under 13 it ends there and nothing is kept. From 13 to 15 your
  answers stay in your browser and no counts are sent.
- From 16, the page sends us counts of how far visitors get: which step was seen or answered, and
  which options were picked. They are added to daily totals per step, with no name, email, IP
  address or age range attached.
- Your answers stay in your browser unless you tick "Keep my answers". Then we keep them, with your
  age range, for 30 days so they can be compared with your partner's, and delete them when you
  untick the box or when the 30 days are up.
- A partner link is random and works for 30 days. Your partner sees how many of your answers
  match; they see your answers only in the full report, and only if both of you kept them.
- Ourio Plus is sold on this site from 18 only, through our payment provider, which handles your
  card and email under its own privacy policy. We receive a reference for the checkout, the plan
  and the subscription's dates, never your card details. The code that adds Plus to the app is
  kept only as a fingerprint, for 30 days.

## Changes
We will say here when this policy changes, and change the date above.
