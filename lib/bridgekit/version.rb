module Bridgekit
  # One version for the three halves. The Swift and Kotlin sources carry the
  # same string (Bridgekit.version); test/version_test.rb fails when they drift.
  VERSION = File.read(File.expand_path("../../VERSION", __dir__)).strip
end
