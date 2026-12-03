# Third-party notices

## bridge-components

bridgekit includes the free (MIT) components of Joe Masilotti's
[bridge-components](https://github.com/joemasilotti/bridge-components),
copied at commit `444ca73` so they can be changed here:

| Component | Web | iOS | Android |
|---|---|---|---|
| `alert` | `app/javascript/bridgekit/controllers/alert_controller.js` | `ios/Sources/Bridgework/AlertComponent.swift` | `dev.bridgekit.bridgework.alert` |
| `button` | `…/button_controller.js` | `ButtonComponent.swift` | `dev.bridgekit.bridgework.button` |
| `form` | `…/form_controller.js` | `FormComponent.swift` | `dev.bridgekit.bridgework.form` |
| `review-prompt` | `…/review_prompt_controller.js` | `ReviewPromptComponent.swift` | `dev.bridgekit.bridgework.reviewprompt` |
| `share` | `…/share_controller.js` | `ShareComponent.swift` | `dev.bridgekit.bridgework.share` |
| `theme` | `…/theme_controller.js` | `ThemeComponent.swift` | `dev.bridgekit.bridgework.theme` |

Plus their shared helpers (`Bridgework`, colors, events) and docs in
`docs/components/`. Its toast, haptic, menu and search are not included:
bridgekit has its own components under those names. Its Pro components are
paid, under a separate licence, and not included.

Changes from upstream: the Android package is `dev.bridgekit.bridgework.*`
instead of `com.masilotti.bridgecomponents.*`; the Stimulus identifiers are
`bridgekit--<name>` instead of `bridge--<name>`; `Bridgework.coreComponents`
lists only the six above.

```
MIT License

Copyright (c) 2025 Joseph Masilotti

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Material Symbols

`android/bridgekit/src/main/res/font/material_symbols.ttf`, used by the
Android `button` and `share` components for their icons, is Google's
[Material Symbols](https://github.com/google/material-design-icons) font,
Copyright Google LLC, under the Apache License, Version 2.0
(https://www.apache.org/licenses/LICENSE-2.0).
