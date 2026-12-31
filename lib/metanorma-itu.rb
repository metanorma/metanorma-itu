require "metanorma/itu"
require "metanorma/itu/presentation"
require "metanorma-core"

if defined? Metanorma::Registry
  Metanorma::Registry.instance.register(Metanorma::Itu::Processor)
end
