require_relative "lib/bridgekit/version"

Gem::Specification.new do |spec|
  spec.name = "bridgekit"
  spec.version = Bridgekit::VERSION
  spec.authors = [ "xkraty" ]
  spec.summary = "Hotwire Native bridge components: the Rails half (Stimulus controllers, ViewComponents, CSS)."
  spec.description = <<~TEXT
    The web half of bridgekit. The iOS (Swift Package) and Android (Gradle
    library) halves live in the same repository and are versioned with it:
    one tag is one message protocol.
  TEXT
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.files = Dir["{app,config,lib}/**/*", "VERSION", "README.md", "LICENSE", "THIRD_PARTY_NOTICES.md"]
  spec.require_paths = [ "lib" ]

  spec.add_dependency "railties", ">= 7.1"
  spec.add_dependency "view_component", ">= 3.0"
end
