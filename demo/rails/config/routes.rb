Rails.application.routes.draw do
  root "home#index"

  get "components/:id", to: "components#show", as: :component
  # A second page for the screens that navigate (title-menu, segments, fab…).
  get "components/:id/next", to: "components#next", as: :next_component

  # What the demo pages post to.
  get "people", to: "demo#people", as: :people
  get "months/:month", to: "demo#month", as: :month
  post "bookings", to: "demo#book", as: :bookings
  post "echo", to: "demo#echo", as: :echo
  post "menu", to: "demo#menu", as: :menu
  post "uploads", to: "demo#upload", as: :uploads
  get "files/sample.pdf", to: "demo#sample_pdf", as: :sample_pdf
  get "files/sample.ics", to: "demo#sample_ics", as: :sample_ics
  post "sign_in", to: "demo#sign_in", as: :sign_in
  delete "sign_in", to: "demo#sign_out"
  post "notification_tokens", to: "demo#notification_token", as: :notification_tokens
  post "stripe/payment", to: "stripe#payment", as: :stripe_payment
  post "stripe/account_session", to: "stripe#account_session", as: :stripe_account_session
  post "stripe/account_link", to: "stripe#account_link", as: :stripe_account_link
  get "stripe/account_link/refresh", to: "stripe#refresh_account_link", as: :stripe_account_link_refresh
  get "stripe/account_link/return", to: "stripe#return_from_account_link", as: :stripe_account_link_return
  delete "stripe/account", to: "stripe#reset_account", as: :stripe_account

  # Hotwire Native's path configuration, loaded by both shells.
  get "configurations/:platform", to: "configurations#show", constraints: { platform: /ios_v1|android_v1/ }, format: :json

  get "up", to: proc { [ 200, {}, [ "ok" ] ] }
end
