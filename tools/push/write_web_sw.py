#!/usr/bin/env python3
"""Write web/firebase-messaging-sw.js for each web app before `flutter build web`.

Usage: python tools/push/write_web_sw.py env/staging.json apps/customer/web apps/web/web

Web push needs this service worker to show a notification while the tab is
closed. It needs the PUBLIC Firebase web values (they ship in every app, they
are not secrets). Without them (Firebase not made yet) the file is removed, and
the apps skip push (PushConfig.isSet is false).
"""
import json
import pathlib
import sys

# Same JS SDK as firebase_core_web (supportedFirebaseJsSdkVersion) in pubspec.lock.
FIREBASE_JS = "13.4.0"
KEYS = {
    "apiKey": "FIREBASE_API_KEY",
    "projectId": "FIREBASE_PROJECT_ID",
    "messagingSenderId": "FIREBASE_SENDER_ID",
    "appId": "FIREBASE_APP_ID_WEB",
}


def render(env: dict) -> str | None:
    config = {k: str(env.get(v, "")).strip() for k, v in KEYS.items()}
    if not all(config.values()):
        return None
    return f"""// Made by tools/push/write_web_sw.py. Do not edit by hand.
// Tapping opens the order. This must stay ABOVE the SDK: its own listener stops
// every listener added after it, so the tap did nothing (B365-105).
self.addEventListener('notificationclick', (event) => {{
  event.stopImmediatePropagation();
  event.notification.close();
  const data = (event.notification.data && event.notification.data.FCM_MSG &&
    event.notification.data.FCM_MSG.data) || {{}};
  // A call: the open page rings by itself, so only bring it to the front.
  const call = data.type === 'call';
  const path = data.order_id && !call ? '/#/orders/' + encodeURIComponent(data.order_id) : '/';
  event.waitUntil(clients.matchAll({{ type: 'window', includeUncontrolled: true }}).then((list) => {{
    const c = list.find((w) => 'focus' in w);
    if (!c) return clients.openWindow(path);
    // This worker does not control the page, so it cannot navigate it: the page
    // listens for this message (web/index.html) and opens the order itself.
    if (!call && data.order_id) c.postMessage({{ byaheOpen: path }});
    return c.focus();
  }}));
}});

importScripts('https://www.gstatic.com/firebasejs/{FIREBASE_JS}/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/{FIREBASE_JS}/firebase-messaging-compat.js');
firebase.initializeApp({json.dumps(config, indent=2, sort_keys=True)});
// Notification messages are shown by the SDK.
firebase.messaging();
"""


def main(argv: list[str]) -> int:
    if len(argv) < 3:
        print(__doc__)
        return 2
    env = json.loads(pathlib.Path(argv[1]).read_text())
    text = render(env)
    for folder in argv[2:]:
        out = pathlib.Path(folder) / "firebase-messaging-sw.js"
        if text is None:
            out.unlink(missing_ok=True)
            print(f"{out}: no Firebase web values, push off (file removed)")
        else:
            out.write_text(text)
            print(f"{out}: written")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
