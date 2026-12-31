# frozen_string_literal: true

require "moxml"
require "metanorma/presentation"
require "metanorma/itu/presentation"

module Metanorma
  module Itu
    module Docx
      # Fills the legacy Liquid templates (title page, running header and
      # footer) with the document's metadata, as the legacy Word converter
      # read it from Presentation XML.
      class Metadata
        attr_reader :doctype, :script, :draft_warning

        # +xml+ is the document, +draft_warning+ the paragraphs of the
        # warning on an unpublished one, each as [class, text].
        def initialize(xml, draft_warning = [])
          @draft_warning = draft_warning
          docxml = Moxml.parse(xml, strict: false)
          @converter = Metanorma::Itu::Presentation::XrefHost.new({})
          @converter.convert_init(xml, "document", false)
          @converter.info(docxml, nil)
          @doctype = text(docxml, "doctype")
          @script = text(docxml, "script") || "Latn"
        end

        # +template+ is a file in ../html.
        def render(template)
          path = File.join(__dir__, "..", "presentation", "html", template)
          @converter.populate_template(File.read(path, encoding: "utf-8"),
                                       :word)
        end

        # The heading of the page number column of the contents.
        def page_label
          @converter.i18n.page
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
