# review

Asks the OS for its rating prompt (App Store or Google Play), which the OS
may or may not show.

| Half | File |
|---|---|
| Rails | `Bridgekit::Review` (`app/components/bridgekit/review.rb`) |
| Web | `bridgekit--review` (`app/javascript/bridgekit/controllers/review_controller.js`) |
| iOS | `ReviewComponent` (`ios/Sources/Bridgekit/ReviewComponent.swift`) |
| Android | `ReviewComponent` (`android/bridgekit/src/main/java/dev/bridgekit/ReviewComponent.kt`) |

## Markup

On a page where a rating is welcome, after something went well (a booking
confirmed, the tenth one done):

```erb
<%= render Bridgekit::Review.new if current_user.bookings.confirmed.count == 10 %>
```

Or on a tap, with `Bridgekit::Review.data` on an element of the app's:

```erb
<%= link_to "Rate the app", "#", data: Bridgekit::Review.data %>
```

The element `Review.new` renders is hidden and empty. `Review.data(data:)`
merges the element's own data.

Ask for a rating where people are happy, never in the middle of a task, and
not from a button that promises the prompt: the OS decides whether it shows.

## Web fallback

None. In browsers nothing happens. Hide a "Rate the app" link outside the
shells with `data-bridgekit-requires="review"`, or leave it out.

## Messages

Web → native:

| Event | Data | When |
|---|---|---|
| `request` | `{}` | Once per element when it appears (not again from Turbo's cache or its preview), or on the `request` action. |

No reply: neither OS says whether it showed anything.

## Native rendering

The native side asks at most once per app launch, however many pages ask.
Each OS then applies its own limits.

- **iOS:** `AppStore.requestReview(in:)` (iOS 16+), or
  `SKStoreReviewController.requestReview(in:)`, for the screen's window
  scene. Apple shows the prompt at most three times a year per app, never in
  TestFlight, and always in a development build.
- **Android:** Play In-App Review: `ReviewManager.requestReviewFlow()`, then
  `launchReviewFlow`. The library depends on `com.google.android.play:review`
  for it. Play shows nothing in a build not installed from Play, and keeps
  its own quota. To test, use internal app sharing or an internal test
  track.
