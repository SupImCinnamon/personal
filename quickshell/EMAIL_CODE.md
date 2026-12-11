# Email code watcher

When a website asks for an email verification code, the Firefox extension arms
the Quickshell island. The island watches your Gmail inbox, extracts the code,
and shows it masked until you ask to see it.

There is intentionally **no hotkey**: the extension detects the prompt, or you
click its toolbar button to arm it manually.

## One-time setup

1. Enable IMAP in Gmail (Settings → Forwarding and POP/IMAP), then create a
   Gmail **app password** (Google Account → Security → 2-Step Verification →
   App passwords). Regular account passwords are not accepted over IMAP.

2. Run:

   ```sh
   python3 ~/.config/quickshell/scripts/email_code_setup.py --provider gmail
   ```

   The script tests the login, stores the app password in gnome-keyring with
   `secret-tool`, and writes `~/.config/quickshell/email-code.json` with mode
   `0600`. The password is not stored in that file.

3. Load the Firefox extension:

   - Open `about:debugging#/runtime/this-firefox`.
   - Click **Load Temporary Add-on…**.
   - Select `~/.config/quickshell/browser-extension/manifest.json`.

   Temporary add-ons disappear when Firefox exits. For a permanent install,
   sign the extension with `web-ext sign`, or use a Firefox build that permits
   unsigned extensions. A ready-to-load `.xpi` is also in
   `browser-extension/email-code-watcher.xpi`.

The native messaging host is already installed at
`~/.mozilla/native-messaging-hosts/email_code_watcher.json`. If the toolbar
badge shows a red `!` and you just installed it, restart Firefox once so it
rescans that directory.

## Usage

- The extension arms automatically when it sees an OTP field, an email-code
  hint with a numeric field, a “send code” button, or an email form submission.
- The island opens briefly, says “Watching your inbox…”, then hides again. The
  watcher keeps running quietly.
- When a matching email arrives, the island expands with the sender and a
  masked code. The email subject is not displayed — providers often put the
  code there.
- Click **Reveal** (or the card) to see the code for 12 seconds.
- **Copy** works even while the code is masked. It copies the code, removes the
  new entry from cliphist, and clears the clipboard after 60 seconds if it still
  contains the code.
- **Check now** reconnects and catches up; **Dismiss** clears the code and stops
  watching.
- If a screencast is active, the code stays hidden and the card says so.
  Copying still works.

The browser toolbar icon also arms the watcher manually; a green badge means
the native host accepted the request.

## Security model

- Mail is opened read-only (`EXAMINE` + `BODY.PEEK`); messages are never marked
  read, moved, or deleted.
- No email body or code is written to disk, logs, or notification history.
- The email subject is not displayed, because providers such as Riot Games put
  the code directly in it. The sender is shown and the code is redacted from it
  if it ever appears there.
- HTML mail is never rendered; links and remote images are never loaded.
- The main island surface only ever receives masked dots. The real code is
  drawn in a separate card-sized layer surface with namespace
  `quickshell-email-code`.
- niri's layer rule:

  ```kdl
  layer-rule {
      match namespace="^quickshell-email-code$"
      block-out-from "screen-capture"
  }
  ```

  blacks out only that card in screencasts and screenshots. The rest of the
  island stays visible.
- While a screencast is detected, the overlay is disabled even if the
  compositor rule is missing.
- Clipboard history is purged for the code; the clipboard auto-clears.
- Limitations: root/debugger access, another clipboard manager, or a camera
  pointed at the screen are outside the threat model.

## Troubleshooting

- **“Email watcher isn't set up”** — run the setup script above.
- **“Couldn't sign in”** — use a Gmail app password, not the account password;
  make sure 2-Step Verification is enabled.
- **Extension does nothing** — check that the temporary add-on is still loaded
  after a Firefox restart, and that the native host manifest exists.
- **Code not detected** — the email must contain a 4–8 digit code (or a
  verification-code-like alphanumeric token) near words such as “code”,
  “verification”, “login”, “vérification”, “verificatie”, etc.
- **Timing check** — run `qs ipc call island emailCodeInfo`. It reports when the
  email was received, when the watcher detected it, and the watcher-to-island
  latency, without exposing the code.
- **Remove the setup**:

  ```sh
  python3 ~/.config/quickshell/scripts/email_code_setup.py --remove
  ```

  Then remove the temporary add-on in `about:debugging`.
