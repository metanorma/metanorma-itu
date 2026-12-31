# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"
require_relative "ooxml"
require_relative "paragraphs"

module Metanorma
  module Itu
    module Docx
      # ITU's table of contents: two levels, those of the annexes included,
      # without the preface, the page numbers under a heading of their own.
      # The ISO contents have three levels and the annexes' titles alone.
      class TocBuilder < Metanorma::Iso::Docx::TocBuilder
        LEVELS = 2
        FIELD = ' TOC \o "1-2" \h \z \t "ANNEX,1,Biblio Title,1" '
        # The right edge of the text, where the page numbers end.
        PAGE_LABEL_TAB = 9639
        # The tab stops of the Normal style, which come before it.
        INHERITED_TABS = [794, 1191, 1588, 1985].map do |position|
          "<w:tab w:val=\"clear\" w:pos=\"#{position}\"/>"
        end.join.freeze

        def initialize(resolver, inline_renderer, context, page_label)
          super(resolver, inline_renderer, context)
          @page_label = page_label
        end

        private

        def render_toc_heading(model, doc)
          heading = []
          super(model, heading)
          clause = Array(model.preface&.clause).find { |c| toc_clause?(c) }
          clause and Metanorma::Iso::Docx::Renderers::Anchoring
            .anchor(@context, clause, heading.first)
          heading.each { |para| doc << para }
          doc << page_label
        end

        def page_label
          Uniword::Wordprocessingml::Paragraph.from_xml(
            "<w:p xmlns:w=\"#{Paragraphs::W}\"><w:pPr><w:keepNext/>" \
            "<w:tabs>#{INHERITED_TABS}" \
            "<w:tab w:val=\"right\" w:pos=\"#{PAGE_LABEL_TAB}\"/></w:tabs>" \
            "</w:pPr><w:r><w:tab/></w:r><w:r><w:rPr><w:b/></w:rPr>" \
            "<w:t>#{Ooxml.escape(@page_label)}</w:t></w:r></w:p>",
          )
        end

        def add_preface_entries(_entries, _preface); end

        def add_clause_entries(entries, clause, level)
          super if level <= LEVELS
        end

        def add_annex_entry(entries, annex)
          super
          section_children(annex).each do |clause|
            add_clause_entries(entries, clause, LEVELS)
          end
        end

        def render_toc_heading_text(node, runs)
          annex = node.is_a?(Metanorma::Iso::Document::Sections::IsoAnnexSection)
          render_toc_heading_source(node, EntryText.new(runs, numbered: !annex))
        end

        # An entry's text, plain where the heading is bold, with the tab
        # between a clause's number and its title kept.
        class EntryText < HeadingTextSink
          def initialize(para, numbered:)
            super(para)
            @numbered = numbered
          end

          def <<(element)
            element = element.build if
              element.is_a?(Uniword::Builder::RunBuilder)
            return super unless element.is_a?(Uniword::Wordprocessingml::Run)
            return number_tab(element) if @numbered && element.tab

            element.properties&.bold = nil
            super
          end

          private

          def number_tab(tab)
            @numbered = false
            @after_separator = true
            @para << tab
            self
          end
        end

        def instr_text_run(text)
          super(text == TOC_FIELD_INSTRUCTION ? FIELD : text)
        end
      end
    end
  end
end
