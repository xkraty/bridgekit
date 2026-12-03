> Copied from [joemasilotti/bridge-components](https://github.com/joemasilotti/bridge-components/blob/main/docs/components/form.md) (MIT, Copyright (c) 2025 Joseph Masilotti). Controller identifiers are `bridgekit--` here instead of `bridge--`; the `data-bridge-*` attributes are unchanged.

# Form Component

Replaces a form's submit `<button>` with a native one that disables during submission.

The title of the native button will get set from the HTML `<button>`'s `innerText`. Override this by setting `data-bridge-title`.

Make sure to wire up the two `data-action` attributes to ensure the button disables while the form submission is in progress.

![Form Component examples](https://github.com/joemasilotti/bridge-components/blob/main/resources/screenshots/form.png)

```erb
<%= form_with model: @model, data: {
  controller: "bridgekit--form",
  action: "turbo:submit-start->bridgekit--form#submitStart turbo:submit-end->bridgekit--form#submitEnd"
} do |form| %>
  <%# ... %>

  <%= form.submit "Submit form", data: {
    bridgekit__form_target: "submit",
    bridge_title: "Submit"
  } %>
<% end %>
```

<details>
<summary>HTML version</summary>

```html
<form 
  data-controller="bridgekit--form"
  data-action="turbo:submit-start->bridgekit--form#submitStart turbo:submit-end->bridgekit--form#submitEnd"
  >
  <!-- ... -->

  <button
    type="submit"
    data-bridgekit--form-target="submit"
    data-bridge-title="Submit"
  >
    Submit form
  </button>
</form>
```
</details>

## Customizing submit button colors

On iOS, the color of the submit button will default to your [app's tint color](https://developer.apple.com/documentation/xcode/specifying-your-apps-color-scheme), set via `AccentColor` in Assets.xcassets. Override this by adding a new color named `BridgeworkFormColor`. Or set all UI elements provided by this library with a new color named `BridgeworkColor`.

On Android, the color of the submit button will default to Material's `colorOnSurface`. Override this by adding a new color to `colors.xml` named `bridgework_form_color`. Or set all UI elements provided by this library with a new color named `bridgework_color`.

These defaults can be overridden (on both platforms) for individual submit buttons by setting a HEX code for `data-bridge-color` in the HTML.

```erb
<%= form_with model: @model, data: {
  controller: "bridgekit--form",
  bridge_color: "#804F9F"
} do |form| %>
  <%# ... %>
<% end %>
```

<details>
<summary>HTML version</summary>

```html
<form data-controller="bridgekit--form" data-bridge-color="#804F9F">
  <!-- ... -->
</form>
```
</details>

## Hide the HTML submit button

Hide the HTML submit button when the "form" component is registered with the following CSS.

```css
[data-bridge-components~="form"]
[data-controller~="bridgekit--form"]
[type="submit"] {
  display: none;
}
```
