# sign-in

Sign in with Apple and with Google, natively. Google refuses its sign-in
inside web views, and Apple expects its own sheet in an app that offers
other social logins. The button gets an id token from the provider and
posts it to the app's server, which verifies it and signs the person in;
the server's redirect is followed like any sign-in form's.

| Half | File |
|---|---|
| Rails | `Bridgekit::SignIn` (`app/components/bridgekit/sign_in.rb`) |
| Web | `bridgekit--sign-in` (`app/javascript/bridgekit/controllers/sign_in_controller.js`) |
| iOS | `SignInComponent` (`ios/Sources/Bridgekit/SignInComponent.swift`) |
| Android | `SignInComponent` (`android/bridgekit/src/main/java/dev/bridgekit/SignInComponent.kt`) |

## Markup

```erb
<% session[:sign_in_nonce] = SecureRandom.urlsafe_base64(24) %>
<%= render Bridgekit::SignIn.new(provider: :apple, url: native_session_path, nonce: session[:sign_in_nonce],
      label: "Sign in with Apple", class: "btn btn-apple") %>
<%= render Bridgekit::SignIn.new(provider: :google, url: native_session_path, nonce: session[:sign_in_nonce]) do %>
  <%= image_tag "google.svg", alt: "" %> Continue with Google
<% end %>
```

It renders a `<form method="post" action="url">` with the authenticity
token and a submit button. In the app, the button opens the provider's
sheet; on success the form posts:

| Param | Meaning |
|---|---|
| `provider` | `apple` or `google` |
| `id_token` | The provider's signed JWT: verify it on the server |
| `nonce` | The nonce given, also inside the token |
| `authorization_code` | Apple only: for Apple's token endpoint, if the server wants a refresh token |
| `email`, `given_name`, `family_name` | Apple only, and only the first time a person signs in to the app: save them then |

| Option | Default | Meaning |
|---|---|---|
| `provider:` | required | `:apple` or `:google`. |
| `url:` | required | Where the form posts. |
| `nonce:` | | A random string the server keeps (in the session) and compares with the token's `nonce` claim, so a token can't be replayed. Strongly recommended. |
| `scope:` | | Nests the params: `scope: :session` posts `session[id_token]`. |
| `label:` | | The button's text; a block is its content instead. |
| `form:` | `{}` | Attributes for the `<form>` (`class:`, `data:`). |
| `class:`, `data:`, … | | Passed to the `<button>`. |

`bridgekit--sign-in:result` fires on the form with `detail: { status,
error? }` (`signed-in`, `cancelled`, `failed`, `unavailable`), for showing
an error.

## Verifying the token

Check the signature against the provider's keys, the issuer, the
audience, the expiry and the nonce. For example with the `jwt` gem:

```ruby
PROVIDERS = {
  "apple"  => { jwks: "https://appleid.apple.com/auth/keys", iss: "https://appleid.apple.com", aud: "com.example.app" },
  "google" => { jwks: "https://www.googleapis.com/oauth2/v3/certs", iss: ["https://accounts.google.com", "accounts.google.com"],
                aud: "1234-abc.apps.googleusercontent.com" }
}

def verified_claims(provider, token, nonce)
  config = PROVIDERS.fetch(provider)
  jwks = Rails.cache.fetch("jwks/#{provider}", expires_in: 1.hour) { JSON.parse(Net::HTTP.get(URI(config[:jwks]))) }
  claims, = JWT.decode(token, nil, true, algorithms: ["RS256"], jwks: { keys: jwks["keys"] },
                       iss: config[:iss], verify_iss: true, aud: config[:aud], verify_aud: true)
  claims if ActiveSupport::SecurityUtils.secure_compare(claims["nonce"].to_s, nonce.to_s)
end
```

Find the account by `sub` (stable per provider and app), not by email:
Apple may give a relay address, and only once.

## Web fallback

None: the form is hidden in browsers and in app builds without the
component, so the page keeps its own web sign-in (OmniAuth) for those.
Apple's button also hides itself in the Android app, where there is no
native Sign in with Apple.

## Messages

Web → native: `sign-in` with `{ "provider": "google", "nonce": "…" }`.

Native → web, the reply:

```json
{ "status": "signed-in", "provider": "apple", "idToken": "eyJ…", "authorizationCode": "c1…",
  "nonce": "…", "email": "rita@example.com", "givenName": "Rita", "familyName": "Pérez" }
```

## Native rendering

- **iOS, Apple:** `ASAuthorizationController` with an Apple ID request
  (name and email). Add the **Sign in with Apple** capability to the app.
  The token's audience is the app's bundle id.
- **iOS, Google:** Google's OAuth for iOS apps (authorization code + PKCE)
  in an `ASWebAuthenticationSession`, the system's browser sheet, which
  Google allows. No Google SDK. Create an **iOS** OAuth client in Google
  Cloud for the bundle id and give its client id as
  `SignInComponent.googleClientID = "1234-abc.apps.googleusercontent.com"`
  or Info.plist's `GIDClientID`. The redirect is the reversed client id
  and needs no URL type. The token's audience is that client id. iOS asks
  "App wants to use google.com to sign in" first; that is the system's.
- **Android:** Credential Manager with Sign in with Google (`GetSignInWithGoogleOption`, the account sheet). Create a **Web application** OAuth client in Google Cloud (Google issues Android tokens to it) plus an Android client for the package and signing key, and give the web client's id as `SignInComponent.googleServerClientId` or a string resource `bridgekit_google_client_id`. The token's audience is the web client id, so the server accepts both ids. Apple: `unavailable`, and its button hides itself.
