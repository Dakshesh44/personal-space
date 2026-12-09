# Personal Space Browser Activity Extension

The Manifest V3 extension records active website domains for one registered browser profile. It supports Chrome, Microsoft Edge, and Brave. Install it separately in each browser profile you want to distinguish, then choose a label such as College, Personal, Banking, or Entertainment.

## Install for development

1. Start the Personal Space local backend and confirm its API address and local API key.
2. In the target browser profile, open `chrome://extensions`, `edge://extensions`, or `brave://extensions`.
3. Turn on Developer mode, choose **Load unpacked**, and select this `browser_tracker` folder.
4. Open the extension's **Details** page and choose **Extension options**.
5. Choose the browser, enter a profile label, local API URL (normally `http://127.0.0.1:8000`), and the configured local API key. Save and connect.
6. Repeat steps 2–5 in every profile you want to track, using a distinct label for each one.
7. Open Personal Space → Analytics → Website activity. Usage appears after the first active browsing intervals are synced.

## Collection behavior

The extension records only HTTP/HTTPS hostnames and active durations. It does not save page titles, URL paths, query strings, page content, clicks, or keystrokes. Tracking pauses when the browser profile loses focus, the device has been idle for 60 seconds, or tracking is switched off from the extension popup. Short intervals are periodically buffered in extension-local storage and sent to the local API when it is reachable. Private/incognito windows are not tracked unless the extension is separately allowed in those windows; keep that browser setting off for the default privacy behavior.

The local API key is used once during profile pairing and is not retained. Personal Space issues a random profile-specific token; the extension stores that token locally. It is scoped to website activity for that one profile. Use only the local API address; the setup page rejects non-loopback addresses. Keep browser profile access protected.
