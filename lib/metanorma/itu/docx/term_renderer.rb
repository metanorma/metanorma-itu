# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"
require_relative "line_breaks"

module Metanorma
  module Itu
    module Docx
      # A term as ITU sets it, in one paragraph: "3.1.1  amendment [source]:
      # definition", where ISO gives each part a paragraph of its own.
      class TermRenderer < Metanorma::Iso::Docx::Renderers::TermRenderer
        def render(term, doc)
          first, *others = Array(pick_definition_source(term))
          blocks = first ? definition_blocks(first) : []
          doc << entry(term, first, blocks)
          render_admitted_designations(term, doc)
          render_deprecated_designations(term, doc)
          blocks.each { |block| render_block(block, doc) }
          others.each { |defn| render_definition(defn, doc, lead: false) }
          render_term_trailing_blocks(term, doc)
        end

        private

        def entry(term, definition, blocks)
          para = build_paragraph(:term_num)
          with_bookmark(term, para) { add_number(term, para) }
          add_designations(term, para)
          para << " " if definition
          add_definition(definition, blocks, para)
          para
        end

        def add_number(term, para)
          number = attribute_value(term, :fmt_name) or return
          runs = []
          @inline_renderer.render_heading(number, para_like(para, runs))
          runs.each { |run| para << embolden(run) }
          para << tab
        end

        # The heading renderer asks its target for the paragraph style.
        def para_like(para, runs)
          Collector.new(para.style, runs)
        end

        Collector = Struct.new(:style, :runs) do
          def <<(run)
            runs << run
            self
          end
        end

        def embolden(run)
          run.is_a?(String) and
            run = Uniword::Wordprocessingml::Run.new(text: run)
          return run unless run.is_a?(Uniword::Wordprocessingml::Run)

          run.properties ||= Uniword::Wordprocessingml::RunProperties.new
          run.properties.bold = Uniword::Properties::Bold.new(value: true)
          run
        end

        def tab
          Uniword::Wordprocessingml::Run
            .new(tab: Uniword::Wordprocessingml::Tab.new)
        end

        # The source stands between the designation and its colon.
        def add_designations(term, para)
          pick_designation_values(term, :fmt_preferred, :preferred)
            .each_with_index do |designation, i|
              para << "; " if i.positive?
              @inline_renderer.render(designation, para)
            end
          sources = term_sources(term)
          add_sources(sources, para) if sources.any?
        end

        def add_sources(sources, para)
          colon = take_colon(para)
          sources.each do |source|
            para << " "
            @inline_renderer.render(source, para)
          end
          para << colon
        end

        # Removes the closing colon and returns it; "" if there is none.
        def take_colon(para)
          run = para.model.runs.last
          text = Array(run&.text).map(&:content).join
          return "" unless text.end_with?(":")

          if text == ":" then LineBreaks.remove_last_run(para.model)
          else run.text = text.delete_suffix(":")
          end
          ":"
        end

        # Takes the definition's opening paragraph off +blocks+.
        def add_definition(definition, blocks, para)
          definition or return
          return @inline_renderer.render(definition, para) if blocks.empty?

          anchor_paragraph(definition, para)
          blocks.first.is_a?(DEFINITION_PARAGRAPH) or return
          paragraph = blocks.shift
          @inline_renderer.render(paragraph, para)
          anchor_paragraph(paragraph, para)
        end

        def render_block(block, doc)
          return @walker.dispatch(block, doc) unless
            block.is_a?(DEFINITION_PARAGRAPH)

          render_definition_paragraph(block, doc, nil, false)
        end

        # The spacing is that of the styles.
        def apply_compact_spacing(_para); end

        def apply_definition_spacing(_para, _lead); end
      end
    end
  end
end
