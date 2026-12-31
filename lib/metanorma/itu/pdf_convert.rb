require "metanorma/output"
require "fileutils"

module Metanorma
  module Itu
    # A {Converter} implementation that generates PDF HTML output, and a
    # document schema encapsulation of the document for validation
    class PdfConvert < ::Metanorma::Output::XslfoConvert
      def presentation_xml_converter
        Presentation::XMLConvert.new(language: @lang, script: @script)
      end

      def initialize(options)
        @libdir = File.expand_path("../../isodoc/itu", __dir__)
        @hierarchical_assets = options[:hierarchicalassets]
        super
      end

      def pdf_stylesheet(_docxml)
        if File.exist?(File.join(@libdir, "itu.#{@doctype}.xsl"))
          "itu.#{doctype}.xsl"
        else
          "itu.recommendation.xsl"
        end
      end
    end
  end
end
