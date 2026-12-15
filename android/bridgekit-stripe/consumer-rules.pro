# Applied to apps that use bridgekit-stripe, when they shrink with R8.
# Stripe's SDK ships its own rules; the messages are parsed with
# kotlinx.serialization, whose generated serializers R8 keeps by itself.
