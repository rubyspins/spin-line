require_relative "lib/spin_line/version"

Gem::Specification.new do |spec|
  spec.name = "spin-line"
  spec.version = SpinLine::VERSION
  spec.authors = ["SpinLine contributors"]
  spec.summary = "LINE Login, webhooks and Messaging API for CRuby and Spinel"
  spec.description = "Unofficial LINE client: sign-in with state, nonce and PKCE, webhook signatures, and sending messages. No gem dependencies."
  spec.license = "MIT"
  spec.homepage = "https://github.com/rubyspins/spin-line"
  spec.required_ruby_version = ">= 3.4"

  # Explicit file list works before the first git commit and ships both require spellings.
  spec.files = [
    "LICENSE",
    "CHANGELOG.md",
    "README.md",
    "spin.toml",
    "spin-line.rb",
    "spin_line.rb",
    *Dir.glob("lib/**/*.rb", base: __dir__).sort,
    *Dir.glob("sig/**/*.rbs", base: __dir__).sort
  ].uniq
  spec.require_paths = ["lib"]
  # rbs -I sig validate checks the signatures in sig/ (bin/verify runs it).
  spec.add_development_dependency "rbs", ">= 3.4", "< 5"
  spec.metadata = {
    "rubygems_mfa_required" => "true",
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md"
  }
end
