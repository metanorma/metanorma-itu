# frozen_string_literal: true

require "isodoc/iso/docx/adapter"

module IsoDoc
  module Itu
    module Docx
      # The ISO section breaks on ITU's page: the page size of the legacy
      # @page rules, and a title page with ITU's cover margins and no
      # running header or footer.
      class SectionManager < IsoDoc::Iso::Docx::SectionManager
        def initialize(resolver, header_footer_renderer, layout)
          super(resolver, header_footer_renderer)
          @layout = layout
        end

        def text_width(section)
          @layout.text_width(section)
        end

        def insert_cover_section(doc)
          append_section_paragraph(
            doc, build_section(margins: @layout.margins(:cover))
          )
        end

        private

        def build_section(margins:, page_numbering: nil)
          sec = super
          sec.page_size = Uniword::Wordprocessingml::PageSize.new(
            width: @layout.page_width, height: @layout.page_height,
          )
          sec
        end
      end
    end
  end
end
