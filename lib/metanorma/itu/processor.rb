require "metanorma/processor"

module Metanorma
  module Itu
    class Processor < Metanorma::Processor
      # :doc and :docx name the same file, and the compile runs output
      # formats in parallel: one DOCX write at a time.
      DOCX_LOCK = Thread::Mutex.new

      def initialize
        @short = :itu
        @input_format = :asciidoc
        @asciidoctor_backend = :itu
      end

      def output_formats
        super.merge(
          html: "html",
          doc: "docx",
          docx: "docx",
          pdf: "pdf",
        )
      end

      # Metanorma::Docx reads presentation XML: without this the compile
      # hands :doc and :docx the semantic XML, which has no fmt-* renderings.
      def use_presentation_xml(ext)
        return true if %i[doc docx].include?(ext)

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
        when :html then output_html(isodoc_node, inname, outname, options)
        when :doc, :docx
          # :doc is another name for :docx; DOCX content always goes to a
          # .docx file, never a .doc one.
          output_docx(isodoc_node, inname, outname)
        when :pdf
          Metanorma::Itu::PdfConvert.new(options).convert(inname, isodoc_node,
                                                       nil, outname)
        when :presentation
          Metanorma::Itu::Presentation::XMLConvert.new(options).convert(
            inname, isodoc_node, nil, outname
          )
        else
          super
        end
      end

      private

      def output_html(isodoc_node, inname, outname, options)
        fonts = { body: options[:bodyfont], header: options[:headerfont],
                  monospace: options[:monospacefont] }.compact
        Metanorma::Core::Isodoc.create(
          :itu, presxml: false, html_engine: :document,
                lang: options[:language] || "en",
                script: options[:script] || "Latn",
                fonts: fonts.empty? ? nil : fonts
        ).convert(inname, isodoc_node, nil, outname)
      end

      # ITU's DOCX format (metanorma/metanorma#1930), from the presentation
      # XML.
      def output_docx(isodoc_node, inname, outname)
        require "metanorma/itu/docx/adapter"
        xml = isodoc_node || File.read(inname, encoding: "utf-8")
        xml = xml.to_xml if xml.respond_to?(:to_xml)
        DOCX_LOCK.synchronize do
          Metanorma::Itu::Docx::Adapter.new.convert(xml, docx_name(outname))
        end
      end

      def docx_name(outname)
        outname.to_s.sub(/\.doc\z/i, ".docx")
      end
    end
  end
end
