lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/itu/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma-itu"
  spec.version       = Metanorma::Itu::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Metanorma for the ITU"
  spec.description   = <<~DESCRIPTION
    Metanorma for the ITU.
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/metanorma-itu"
  spec.license       = "BSD-2-Clause"

  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec})
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  # the templates read the bibdata.* Liquid object; 3.7.21 parses presentation
  # XML language variants and gives it to the Word header (isodoc#917)
  spec.add_dependency "isodoc", ">= 3.7.21"
  spec.add_dependency "metanorma-iso", ">= 3.4.2"
  # Stand on the top of the 3.5 line (the fleet's standoc-floor convention):
  # ITU's CI then tests current standoc rather than the 3.5.42-era releases.
  spec.add_dependency "metanorma-standoc", "~> 3.5.47"
  # mathml1 writes the flavor number symbols through the Plurimath 0.12
  # symbols= writer (localizer_symbols= is gone on 0.12)
  spec.add_dependency "plurimath", "~> 0.12"
  spec.add_dependency "pubid", "~> 2.0.3"
  spec.add_dependency "tzinfo-data" # we need this for windows only

  spec.add_development_dependency "debug"
  spec.add_development_dependency "canon", "~> 0.3"
  spec.add_development_dependency "guard", "~> 2.14"
  spec.add_development_dependency "guard-rspec", "~> 4.7"
  spec.add_development_dependency "openssl"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.6"
  spec.add_development_dependency "rubocop", "~> 1"
  spec.add_development_dependency "rubocop-performance"
  spec.add_development_dependency "sassc-embedded", "~> 1"
  spec.add_development_dependency "simplecov", "~> 0.15"
  spec.add_development_dependency "timecop", "~> 0.9"
  spec.add_development_dependency "webmock"
end
