# verify

Face ID, Touch ID or the phone's passcode before one action goes ahead:
showing a card number, deleting an account, confirming a payout. It holds
the click or the form's submit and replays it once the person is
verified, so the link, button or form does what it always does.

| Half | File |
|---|---|
| Rails | `Bridgekit::Verify.data` (`app/components/bridgekit/verify.rb`) |
| Web | `bridgekit--verify` (`app/javascript/bridgekit/controllers/verify_controller.js`) |
| iOS | `VerifyComponent` (`ios/Sources/Bridgekit/VerifyComponent.swift`) |
| Android | `VerifyComponent` (`android/bridgekit/src/main/java/dev/bridgekit/VerifyComponent.kt`) |

## Markup

```erb
<%= link_to "Show card number", card_path, data: Bridgekit::Verify.data(reason: "Show your card number") %>
<%= button_to "Delete account", account_path, method: :delete,
      form: { data: Bridgekit::Verify.data(reason: "Delete your account", on: :submit, data: { turbo_confirm: "Sure?" }) } %>
```

| Option | Default | Meaning |
|---|---|---|
| `reason:` | required | Shown in the system prompt (and under Face ID's). |
| `on:` | `:click` | `:click` for a link or button, `:submit` for a form. |
| `strict:` | `false` | On a phone with no passcode set, the action goes ahead unless strict. |
| `data:` | | The element's own data, merged. |

`bridgekit--verify:result` fires with `detail: { status }`: `verified`,
`cancelled`, `failed` or `unavailable`.

This is a convenience, not a security boundary: browsers go ahead without
asking, and anyone can call the URL. The server checks what it always
checks.

## Web fallback

The action happens without a prompt.

## Messages

Web → native: `verify` with `{ "reason": "Delete your account" }`.
Native → web, the reply: `{ "status": "verified" }`.

## Native rendering

- **iOS:** `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`:
  biometrics with the passcode as the fallback. Face ID needs
  `NSFaceIDUsageDescription` in the app's `Info.plist` (as for `lock`);
  without it the reply is `unavailable`.
- **Android:** `BiometricPrompt` with the screen lock as the fallback (strong biometrics from Android 11, weak before). `unavailable` with no screen lock.
