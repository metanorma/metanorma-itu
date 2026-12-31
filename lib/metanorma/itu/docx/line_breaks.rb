# frozen_string_literal: true

require "uniword"

module Metanorma
  module Itu
    module Docx
      # Word stretches a justified line that ends in a line break to the
      # full width, and shows an empty line for a break that ends a
      # paragraph. Drops the one and sets paragraphs with the other to the
      # left, unless they have an alignment of their own. The white space
      # of the source after a break is not text either.
      class LineBreaks
        # An emptied run would not be written, and its place in the order of
        # the paragraph's content be taken by the next run.
        def self.remove_last_run(para)
          para.runs.pop
          order = para.element_order
          last = order&.rindex { |element| element.name == "r" }
          order.delete_at(last) if last
        end

        def initialize(stylesheet)
          @justified = Hash.new do |cache, id|
            cache[id] = justified_style?(stylesheet, id)
          end
        end

        def clean(body)
          Array(body.paragraphs).each { |para| clean_paragraph(para) }
          cells(body).each { |cell| clean(cell) }
        end

        private

        def cells(body)
          Array(body.tables).flat_map { |table| Array(table.rows) }
            .flat_map { |row| Array(row.cells) }
        end

        def clean_paragraph(para)
          drop_closing_break(para)
          breaks = Array(para.runs).select { |run| line_break?(run) }
          return if breaks.empty?

          align_left(para)
          breaks.each { |run| trim_after(run, para.runs) }
        end

        def drop_closing_break(para)
          last = closing_run(para)
          self.class.remove_last_run(para) if last && line_break?(last)
        end

        def trim_after(line_break, runs)
          run = runs[runs.index { |r| r.equal?(line_break) } + 1]
          text = Array(run&.text)
          content = text.map(&:content).join
          return unless text.any? && content.match?(/\A[ \n\t]+[^ \n\t]/)

          run.text = content.sub(/\A[ \n\t]+/, "")
        end

        def line_break?(run)
          Array(run.break).any? { |br| br.type.to_s != "page" }
        end

        # The run that ends the paragraph; nil if a link ends it, or if the
        # run is all it has.
        def closing_run(para)
          names = Array(para.element_order).map(&:name).grep_v(/bookmark/)
          para.runs.last if names.last == "r" && names.size > 1
        end

        def align_left(para)
          para.properties ||= Uniword::Wordprocessingml::ParagraphProperties.new
          return if para.properties.alignment ||
            !@justified[para.style&.value || "Normal"]

          para.properties.alignment =
            Uniword::Properties::Alignment.new(value: "left")
        end

        def justified_style?(stylesheet, id)
          [id, "Normal"].each do |style|
            align = stylesheet.styles.dig(style, :declarations)
              .to_h["text-align"]
            return align == "justify" if align
          end
          false
        end
      end
    end
  end
end
