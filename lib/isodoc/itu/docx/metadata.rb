# frozen_string_literal: true

require "nokogiri"

module IsoDoc
  module Itu
    module Docx
      # Fills the legacy Liquid templates (title page, running header and
      # footer) with the document's metadata, as the legacy Word converter
      # read it from Presentation XML.
      class Metadata
        attr_reader :doctype, :script

        def initialize(xml)
          docxml = Nokogiri::XML(xml, &:huge)
          @converter = IsoDoc::Itu::XrefHost.new({})
          @converter.convert_init(xml, "document", false)
          @converter.info(docxml, nil)
          @doctype = text(docxml, "doctype")
          @script = text(docxml, "script") || "Latn"
        end

        # +template+ is a file in ../html.
        def render(template)
          path = File.join(__dir__, "..", "html", template)
          @converter.populate_template(File.read(path, encoding: "utf-8"),
                                       :word)
        end

        def [](key)
          @converter.meta.get[key]
        end

        private

        def text(docxml, name)
          docxml.at("//*[local-name()='bibdata']//*[local-name()='#{name}']")
            &.text
        end
      end
    end
  end
end
