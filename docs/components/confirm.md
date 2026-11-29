# confirm

Every `data-turbo-confirm` on the page becomes a native dialog. There is no
markup of its own: the component takes over Turbo's confirm hook, so the
`button_to … data: { turbo_confirm: }` and `link_to … data: { turbo_method:,
turbo_confirm: }` an app already has ask natively in the shells and with
`window.confirm` in browsers.

| Half | File |
|---|---|
| Web | `bridgekit/confirm.js` (installed by `registerBridgekit`) |
| iOS | `ConfirmComponent` (`ios/Sources/Bridgekit/ConfirmComponent.swift`) |
| Android | `ConfirmComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ConfirmComponent.kt`) |

## Screenshots

Taken in a real app (in Spanish), on the iOS simulator and the Android emulator.

| iOS | Android |
|---|---|
| <img src="../images/confirm-ios.png" width="260" alt="A native confirmation with a red destructive button on iOS"> | <img src="../images/confirm-android.png" width="260" alt="A native confirmation dialog on Android"> |

## Markup

Nothing new is needed. Options sit next to `data-turbo-confirm`:

```erb
<%= button_to "Delete", customer_path(@customer), method: :delete,
      form: { data: { turbo_confirm: "Delete #{@customer.name}?",
                      turbo_confirm_description: "Their appointments are deleted too.",
                      turbo_confirm_button: "Delete",
                      turbo_confirm_destructive: true } } %>

<%= link_to "Cancel appointment", appointment_cancellation_path(@appointment),
      data: { turbo_method: :post, turbo_confirm: "Cancel the appointment?",
              turbo_confirm_button: "Cancel appointment", turbo_confirm_cancel: "Keep it" } %>
```

| Attribute | Meaning |
|---|---|
| `data-turbo-confirm` | Turbo's own: the question, the dialog's title. |
| `data-turbo-confirm-description` | A line under the title. |
| `data-turbo-confirm-button` | The confirm button's label. |
| `data-turbo-confirm-cancel` | The cancel button's label. |
| `data-turbo-confirm-destructive` | `true` (or present) for a confirm that destroys something: red button, an action sheet on iPhone. |

Each option is read from the first element that has it: the submit button,
then the `data-turbo-method` link (Turbo copies only `data-turbo-confirm` to
the hidden form it submits, so bridgekit remembers the link clicked), then
the form.

The page sets its default labels with two meta tags, so they follow the
page's language rather than a string in the app:

```erb
<meta name="bridgekit:confirm-button" content="<%= t("confirm.ok", default: "OK") %>">
<meta name="bridgekit:confirm-cancel" content="<%= t("confirm.cancel", default: "Cancel") %>">
```

A label neither the element nor the page sets is the platform's own: on
iOS the package's own "OK" / "Cancel" (English: bridgekit ships no other
language, so a non-English app sets the meta tags), on Android
`android.R.string.ok` / `cancel`, in the device's language.

## Install

`registerBridgekit(application)` installs the hook. It replaces
`Turbo.config.forms.confirm` (or calls `Turbo.setConfirmMethod` on an older
Turbo), keeping whatever was there before as the fallback. Pass
`registerBridgekit(application, { confirm: false })` to leave Turbo's hook
alone, or `{ turbo: Turbo }` if Turbo isn't on `window`.

An app with its own confirm method sets it before `registerBridgekit`, so
bridgekit keeps it as the fallback; one set afterwards replaces bridgekit's.
Turbo 7's `setConfirmMethod` can't be read back, so there the fallback is
always `window.confirm`.

## Web fallback

The hook decides on every confirm. If the bridge says the app registered
`confirm` (`window.HotwireNative.web.supportsComponent("confirm")`), the
native dialog answers; otherwise the previous hook does: Turbo's
`window.confirm`, or the app's own if it had set one. So browsers and app
builds without the component behave as before.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `show` | `{ title, description?, confirm?, cancel?, destructive, metadata }` | Turbo asks to confirm a submission. |

Native → web:

| Reply to | Data | The web then |
|---|---|---|
| that `show` message | `{ confirmed: boolean }` | Resolves Turbo's promise: `true` submits, `false` doesn't. A reply without `confirmed` is a no. |

The reply goes to the very message (by id), never "the latest show", and
every `show` gets a reply, so the submission doesn't hang: cancel, back, a
tap outside, an unreadable message, a second confirm while one is up, a
screen that can't present, or (Android) the screen stopping with the dialog
open all answer `false`.

## Native rendering

- **iOS:** `UIAlertController`. Destructive on iPhone: an action sheet, the
  confirm action `.destructive`, cancel at the bottom. Everything else, and
  every confirm on iPad or Mac (an action sheet there would need an anchor),
  is an alert with the confirm action preferred (bold) unless destructive.
  Presented over whatever is on screen, a modal included.
- **Android:** `MaterialAlertDialogBuilder`, so the app theme must be a
  Material Components or Material 3 theme. A destructive confirm's button
  takes the theme's `colorError`.

Joe Masilotti's [bridge-components](https://github.com/joemasilotti/bridge-components)
Alert does the same for one element at a time, with a controller on each.
This one is written separately and hooks Turbo instead.
