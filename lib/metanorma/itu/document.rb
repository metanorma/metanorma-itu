# frozen_string_literal: true

require "metanorma/standoc"
require "metanorma/iso/document/models"
require "lutaml/model"
require "pubid"
require "pubid/itu"
# Forward-declare parent namespace so this file is safe to require
# directly (without first requiring metanorma/itu.rb).
module Metanorma
  module Itu
  end
end


module Metanorma
  module Itu::Document
    autoload :Builder, "metanorma/itu/document/builder"
    autoload :Doctype, "metanorma/itu/document/doctype"
    autoload :Root, "metanorma/itu/document/root"
    autoload :Terms, "metanorma/itu/document/terms"
  end
end

# The ITU label pack (normative references preface, terms boilerplate,
# typed-terms titles, extension section names) layers over the core packs
# for the document builder's label lookups.
Metanorma::Document::Builder::Labels.register_pack_dir(
  File.expand_path("../../isodoc/itu", __dir__),
)

# Backwards-compat alias so external consumers that reference
# Metanorma::ItuDocument keep resolving during the transition.
module Metanorma
  existing = defined?(Metanorma::ItuDocument) && Metanorma::ItuDocument
  if !existing.equal?(Metanorma::Itu::Document)
    Metanorma.send(:remove_const, :ItuDocument) if existing
    ItuDocument = Metanorma::Itu::Document
  end
end

if defined?(Metanorma::Registers::Setup.setup_itu_register)
  Metanorma::Registers::Setup.setup_itu_register
end

module Metanorma
  deprecate_constant :ItuDocument
end

require "metanorma-core"

# OCP adoption: ONE registration in the metanorma-core flavor table
# (metanorma-core#18). Renderer resolves lazily; iso-style today.
Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
  name: :itu,
  gem: "metanorma-itu",
  model_root: Metanorma::Itu::Document::Root,
  pubid_module: :"Pubid::Itu",
  renderers: { html: lambda do |_document, **_options|
    require "metanorma/itu/html"
    Metanorma::Itu::Html::Renderer
  end },
))
