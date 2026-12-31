# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
  module Itu
    module Docx
      # The ISO section breaks on ITU's pages: page size, margins, page
      # numbers and first page of the legacy @page rules, and a title page
      # with no running header or footer. The template already holds the
      # text of the headers and footers.
      class SectionManager < Metanorma::Iso::Docx::SectionManager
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

        def insert_front_matter_section(doc)
          append_section_paragraph(doc, running_section(:front))
        end

        # +section+ is the page rule the document's last section follows.
        def apply_body_section(doc, section = :body)
          doc.model.body.section_properties = running_section(section)
        end

        private

        def running_section(name)
          section = build_section(margins: @layout.margins(name),
                                  page_numbering: @layout.page_numbers(name))
          @layout.title_page?(name) and
            section.title_pg = Uniword::Wordprocessingml::TitlePg.new
          add_header_footer_refs(section, @template_references.fetch(:front))
          section
        end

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
