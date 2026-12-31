# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
  module Itu
    module Docx
      # A resolution's annex has its label, "APPENDIX I (to RESOLUTION 1)",
      # in a paragraph of its own ahead of the title. The ISO renderer
      # writes a title before everything else.
      class AnnexRenderer < Metanorma::Iso::Docx::Renderers::AnnexRenderer
        LABEL_CLASS = "supertitle"
        PARAGRAPH = Metanorma::Document::Components::Paragraphs::ParagraphBlock

        private

        def render_section_title(section, doc)
          @labels = labels(section)
          @labels.each { |label| @walker.dispatch(label, doc) }
          super
        end

        # The style of the title starts a page: the label has done so.
        def render_title_content(title, para)
          super
          @labels.empty? and return
          para.model.properties.page_break_before_wrapper =
            Uniword::Properties::PageBreakBefore.new(val: "false")
        end

        def walk_children(section, doc)
          return super if untitled?(section)

          written = labels(section)
          Metanorma::Iso::Docx::Renderers::Walker.new(lambda do |node, target|
            written.any? { |label| label.equal?(node) } or
              @walker.dispatch(node, target)
          end).walk(section, doc)
        end

        def labels(section)
          ret = []
          each_ordered_element(section) do |_, node|
            node.is_a?(PARAGRAPH) && node.class_attr == LABEL_CLASS and
              ret << node
          end
          ret
        end
      end
    end
  end
end
