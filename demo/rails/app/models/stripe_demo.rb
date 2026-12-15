require "net/http"

# Stripe's API for the demo's stripe-payment and stripe-onboarding pages,
# over plain HTTP so the demo needs no stripe gem. Test-mode keys come from
# the environment:
#
#   STRIPE_SECRET_KEY=sk_test_… STRIPE_PUBLISHABLE_KEY=pk_test_… bin/dev
#
# A real app uses the stripe gem: Stripe::PaymentIntent.create(…), and
# passes the objects to Bridgekit::StripePayment.sheet as they are.
module StripeDemo
  API = "https://api.stripe.com"

  class Error < StandardError; end

  module_function

  def configured?
    secret_key.present? && publishable_key.present?
  end

  def secret_key = ENV["STRIPE_SECRET_KEY"]
  def publishable_key = ENV["STRIPE_PUBLISHABLE_KEY"]

  def post(path, params = {})
    request(Net::HTTP::Post.new(URI("#{API}#{path}")).tap { |post| post.body = Rack::Utils.build_nested_query(params) })
  end

  def get(path)
    request(Net::HTTP::Get.new(URI("#{API}#{path}")))
  end

  def request(request)
    raise Error, "Set STRIPE_SECRET_KEY and STRIPE_PUBLISHABLE_KEY (test mode) to try Stripe" unless configured?

    request.basic_auth(secret_key, "")
    request["Content-Type"] = "application/x-www-form-urlencoded"
    response = begin
      Net::HTTP.start(request.uri.host, request.uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) do |http|
        http.request(request)
      end
    rescue SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError => error
      raise Error, "Couldn't reach Stripe: #{error.message}"
    end
    body = JSON.parse(response.body)
    raise Error, body.dig("error", "message") || "Stripe answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    body
  end
end
