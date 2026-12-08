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

  spec.add_dependency "asciidoctor"
  spec.add_dependency "isodoc", ">= 3.7.46"
  spec.add_dependency "lutaml-model", "~> 0.8.214", "!= 0.8.215"
  spec.add_dependency "metanorma-core"
  spec.add_dependency "metanorma-iso", ">= 3.4.2"
  spec.add_dependency "metanorma-standoc", "~> 3.5.48"
  spec.add_dependency "metanorma-utils"
  spec.add_dependency "plurimath", "~> 0.12"
  spec.add_dependency "pubid", "~> 2.0.3"
  spec.add_dependency "relaton", "~> 3.1.30"
  spec.add_dependency "roman-numerals"
end
