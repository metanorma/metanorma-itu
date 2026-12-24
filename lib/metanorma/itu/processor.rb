require "metanorma/processor"
require "metanorma/docx"

module Metanorma
  module Itu
    class Processor < Metanorma::Processor
      def initialize
        @short = :itu
        @input_format = :asciidoc
        @asciidoctor_backend = :itu
      end

      def output_formats
        super.merge(
          html: "html",
          doc: "doc",
          docx: "docx",
          pdf: "pdf",
        )
      end

      # Metanorma::Docx reads presentation XML: without this the compile
      # hands :docx the semantic XML, which has no fmt-* renderings.
      def use_presentation_xml(ext)
        return true if ext == :docx

        super
      end

      def fonts_manifest
        {
          "Arial" => nil,
          "Courier New" => nil,
          "Times New Roman" => nil,
          "Source Han Sans" => nil,
          "Source Han Sans Normal" => nil,
          "STIX Two Math" => nil,
        }
      end

      def version
        "Metanorma::Itu #{Metanorma::Itu::VERSION}"
      end

      def output(isodoc_node, inname, outname, format, options = {})
        options_preprocess(options)
        case format
        when :html
          fonts = { body: options[:bodyfont], header: options[:headerfont],
                    monospace: options[:monospacefont] }.compact
          Metanorma::Core::Isodoc.create(
            :itu, presxml: false, html_engine: :document,
                  lang: options[:language] || "en",
                  script: options[:script] || "Latn",
                  fonts: fonts.empty? ? nil : fonts
          ).convert(inname, isodoc_node, nil, outname)
        when :doc
          IsoDoc::Itu::WordConvert.new(options).convert(inname, isodoc_node,
                                                        nil, outname)
        when :docx
          Metanorma::Docx.convert(isodoc_node || inname, outname)
        when :pdf
          IsoDoc::Itu::PdfConvert.new(options).convert(inname, isodoc_node,
                                                       nil, outname)
        when :presentation
          IsoDoc::Itu::PresentationXMLConvert.new(options).convert(
            inname, isodoc_node, nil, outname
          )
        else
          super
        end
      end
    end
  end
end
