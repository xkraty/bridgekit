require "test_helper"

# One tag is one message protocol: the three halves must say the same version.
class VersionTest < ActiveSupport::TestCase
  ROOT = File.expand_path("..", __dir__)

  test "the Swift package carries the gem's version" do
    assert_includes File.read(File.join(ROOT, "ios/Sources/Bridgekit/Bridgekit.swift")), %(version = "#{Bridgekit::VERSION}")
  end

  test "the Android library carries the gem's version" do
    assert_includes File.read(File.join(ROOT, "android/bridgekit/src/main/java/dev/bridgekit/Bridgekit.kt")), %(VERSION = "#{Bridgekit::VERSION}")
  end

  test "the README installs the gem's version" do
    readme = File.read(File.join(ROOT, "README.md"))
    tags = readme.scan(/tag(?:: "| `)(\d+\.\d+\.\d+)|from `(\d+\.\d+\.\d+)`, product|com\.github\.xkraty\.bridgekit:[\w-]+:(\d+\.\d+\.\d+)/).flatten.compact

    assert_equal [ Bridgekit::VERSION ] * 5, tags
  end
end
