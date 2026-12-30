# Icons

Every icon option in bridgekit (`icon:`, `ios_icon:`, `android_icon:`, now and
in later components such as the FAB) follows one rule: **an asset the app
ships wins; the system's symbol of the same name is the fallback.** The page
names an icon; it never ships one.

| Platform | Looked up first | Then |
|---|---|---|
| iOS | The app's asset catalog (`UIImage(named:in:)` in `Bridgekit.iconBundle`, the main bundle by default), so custom SF Symbols exported from the SF Symbols app work too | `UIImage(systemName:)`, an SF Symbol |
| Android | A drawable in the app (`R.drawable.<name>`, which includes drawables merged in from its libraries) | The platform's `android.R.drawable.<name>` |

So a brand mark (Agendyo's Chacho) is `icon: "chacho"`, an image set named
`chacho` in the iOS asset catalog and `res/drawable/chacho.xml` on Android.

- **Android names** are resource names: lower case, with `.` and `-` turned
  into `_` (`"chacho-mark"` → `chacho_mark`).
- **Android has no system Material Symbols** at runtime. Add the Material
  icons the pages use as vector drawables (Android Studio › New › Vector
  Asset), named as the page names them. bridgekit ships a set only for
  [tabs](tabs.md#icons).
- An unknown name means no icon, never a crash.
- Apps can use the same rule for their own native code:
  `Bridgekit.icon(named:)` on iOS, `Bridgekit.icon(context, name)` on Android.
