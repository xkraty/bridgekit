# Third-party notices

## bridge-components

bridgekit's `share` and `theme` components are based on those of Joe
Masilotti's [bridge-components](https://github.com/joemasilotti/bridge-components)
at commit `444ca73`, and keep their markup (`data-bridge-url`,
`data-bridge-color`, the `hidden` and `theme` values):

| Component | Web | iOS | Android |
|---|---|---|---|
| `share` | `app/javascript/bridgekit/controllers/share_controller.js` | `ios/Sources/Bridgekit/ShareComponent.swift` | `dev.bridgekit.ShareComponent` |
| `theme` | `app/javascript/bridgekit/controllers/theme_controller.js` | `ios/Sources/Bridgekit/ThemeComponent.swift` | `dev.bridgekit.ThemeComponent` |

Changes from upstream: rewritten in bridgekit's own style (Swift 6 in the
Bridgekit module, bridgekit's message parsing on Android, no Jetpack
Compose); the Stimulus identifiers are `bridgekit--<name>` instead of
`bridge--<name>`; the share button joins the bar's other buttons, takes
bridgekit's colours (`Bridgekit.tint`, `BridgekitTint`, `bridgekit_tint`)
and goes on disconnect; a theme change is posted on bridgekit's event
channel. bridgekit's push and permissions components follow the public
docs of bridge-components' Pro components; no Pro code is included.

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

## Material Icons

`android/bridgekit/src/main/res/drawable/bridgekit_share.xml` and
`bridgekit_more_vert.xml` are icons from Google's
[Material Design icons](https://github.com/google/material-design-icons),
Copyright Google LLC, under the Apache License, Version 2.0
(https://www.apache.org/licenses/LICENSE-2.0).

## Material Symbols

The tab icons in `android/bridgekit/src/main/res/drawable/bridgekit_tab_*.xml`
are Google's [Material Symbols](https://github.com/google/material-design-icons),
converted to vector drawables, under the
[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).
