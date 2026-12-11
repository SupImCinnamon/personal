# Quickshell Email Code Watcher (Firefox)

This local extension watches the page for the tell-tale signs of an email
one-time-code prompt and asks Quickshell to start watching your inbox.

It does **not** read email or page contents beyond the local DOM heuristics
needed to recognise the prompt. The native host only receives the page
hostname, so the island can show “requested by …”.

## Load it

1. Open `about:debugging#/runtime/this-firefox` in Firefox.
2. Click **Load Temporary Add-on…**.
3. Pick `manifest.json` in this folder.

Temporary add-ons disappear when Firefox exits. To keep it permanently you can
sign the extension with `web-ext sign` (Mozilla account required) or use a
Firefox build that allows unsigned extensions.

## Native host

The native messaging manifest is installed at:

```
~/.mozilla/native-messaging-hosts/email_code_watcher.json
```

It points at `../scripts/firefox_email_code_host.py`, which calls:

```sh
quickshell ipc call island emailCodeArmFrom <hostname>
```

The toolbar icon also arms the watcher manually and shows a green dot when the
native host accepted the request.

## What triggers it

- `autocomplete="one-time-code"` inputs,
- visible OTP-style inputs with code/verification labels,
- pages that mention an email code and contain a numeric code field,
- “send code” / “email me a code” buttons,
- submitting a form that contains an email field on a page that mentions a code.

The extension arms at most once per page load; the watcher itself expires after
10 minutes.
