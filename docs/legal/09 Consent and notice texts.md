---
tags: [legal, ux-copy]
updated: 2026-12-19
status: DRAFT — for lawyer review.
---
# Consent and notice texts (in-app copy)

Short texts the apps show. Each links to the full document.

## Sign-up (all apps)
☐ I am 18 years old or older.
☐ I agree to the [Terms of Service], [Community Rules] and [Cancellation, Refund and Deposit Policy], and I have read the [Privacy Policy].
☐ *(optional, not pre-ticked)* Send me promos and news by SMS, push or email. I can stop any time.

The "Create account" button stays off until the two required boxes are ticked. Save the version and time of each acceptance.

## OTP screen
"We sent a 6-digit code to 09•• ••• 4321. Never share this code, even with Byahe365 staff."

## Location (customer, first use)
"Allow Byahe365 to use your location to find stores near you and set your delivery pin. You can also type your address instead."

## Background location (Partner app, before the system prompt)
"Byahe365 Partner uses your location **in the background only during an active delivery**, so customers can track their order and your pay uses the right route. A notification shows while tracking is on. Tracking stops when the delivery ends."

## Rider / merchant ID check (sensitive data)
"To keep customers safe and follow Philippine law (Internet Transactions Act, LTO rules), we need your government ID and documents. Only verified Byahe365 staff can see them. We keep them while your account is active plus 1 year. [Privacy Policy]"
☐ I consent to Byahe365 processing my ID documents for verification.

In-app version kyc-v2 (Dec 22 2026, `kycConsentText` in feature_profile kyc_screen.dart) adds: "Your phone also checks that the photo is clear, looks for a face, and reads the ID text to compare the name, age and expiry with your account. The ID text stays on your phone: we keep only the results and a protected code of the ID number to stop duplicate accounts. A person always makes the final decision. No facial recognition is used."

In-app version kyc-v3 (Dec 29 2026, live selfie and automatic check): "Your ID and live selfie will be stored privately for authorized identity reviewers. They turn on cash on delivery or partner registration. Your phone also checks that the photo is clear, looks for a face, and reads the ID text to compare the name, age and expiry with your account. The ID text stays on your phone: we keep only the results and a protected code of the ID number to stop duplicate accounts. In the live selfie the app finds your face and checks that you move and that the light on your face changes. It does not compare your face with your ID or with other people: no facial recognition is used. For customers, if every check passes, the system turns on cash on delivery by itself, with a limit, until our staff look at your ID. In all other cases a person decides. Contact support for an alternative verification method or privacy requests."

In-app version kyc-v4 (Dec 30 2026, face match, D56; for lawyer review): "Your ID and live selfie will be stored privately for authorized identity reviewers. They turn on cash on delivery or partner registration. Our own system compares the face on your ID with your face in the live selfie and gives a score. It also checks that you move and that the light of your screen shows on your face and in your eyes. We keep the score, but no description of your face, and we do not look for you among other people. Your phone checks that the photo is clear and reads the ID text to compare the name, age and expiry with your account. The ID text stays on your phone: we keep only the results and a protected code of the ID number to stop duplicate accounts. If the checks pass, you can go on at once. If the faces do not match, the system asks you to try again, and after some tries a person checks. In all other cases a person decides too. Contact support to ask for a person, for another way to verify, or for privacy requests."

In-app version kyc-v5 (Dec 30 2026, phone check, D59; for lawyer review): the text of kyc-v4 with this added after "to stop duplicate accounts": "On a phone, Google or Apple also tells us if this is a real phone with the real Byahe365 app." And: "If the faces do not match, or a photo is not clear, the system asks you to try again, and after some tries a person checks."

## Large-order deposit (customer chat card)
"This store asks for a deposit of ₱{amount} for orders of ₱{limit} or more. Pay **directly to the store** using the QR below, then tap **Add proof of deposit**. The deposit is deducted from your cash due. Unpaid orders cancel after 30 minutes."

## Chat banner
"Chat and calls are open while your order is active. Keep it about the order. Numbers are hidden. [Report] [Block] · Community Rules"

## Delete account
"Your account closes now and you are signed out. We erase it after 30 days. Until then you can log in and keep it. After that it cannot be undone. We keep orders 7 years for tax, without your name. Rider and merchant ID photos stay 1 year, and their name and business details 2 years, for claims. Finish open orders first. If you hold Byahe365 cash as a rider, hand it in."
The person can also choose "Stop being a rider" or "Close my store" and keep the rest.
[Delete my whole account] (needs the password)

## Merchant QR upload
"Upload your **official** business deposit QR. Byahe365 checks it before customers can see it. Deposits go straight to you."
