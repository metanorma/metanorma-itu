# frozen_string_literal: true

require "uniword"
require_relative "ooxml"
require_relative "paragraphs"

module Metanorma
  module Itu
    module Docx
      # A layout table of the title page templates in WordprocessingML: the
      # widths, margins and rules of its cells and the heights of its rows,
      # from their inline styles.
      class LayoutTable
        TWIPS_PER_PIXEL = 15

        def initialize(node, paragraphs)
          @rows = node.xpath("./tr | ./tbody/tr")
          @paragraphs = paragraphs
        end

        def to_model
          Uniword::Wordprocessingml::Table.from_xml(to_xml)
        end

        def to_xml
          "<w:tbl xmlns:w=\"#{Paragraphs::W}\"><w:tblPr><w:tblW w:w=\"0\" " \
            "w:type=\"auto\"/><w:tblLayout w:type=\"fixed\"/></w:tblPr>" \
            "#{grid}#{@rows.map { |tr| row(tr) }.join}</w:tbl>"
        end

        private

        def grid
          columns = edges.each_cons(2).map do |left, right|
            "<w:gridCol w:w=\"#{right - left}\"/>"
          end
          "<w:tblGrid>#{columns.join}</w:tblGrid>"
        end

        # The column edges in twips. A cell over several columns places only
        # its far edge, so the edges come from all rows together; the second
        # pass sets those that hang on an edge of a later row.
        def edges
          known = { 0 => 0 }
          2.times { @rows.each { |tr| add_edges(tr, known) } }
          (0..known.keys.max).each_with_object([]) do |column, list|
            list << [known[column] || 0, list.last || 0].max
          end
        end

        def add_edges(row, known)
          column = 0
          cells(row).each do |td|
            left = known[column]
            column += span(td)
            left && width(td) and known[column] ||= left + width(td)
          end
        end

        def cells(row)
          row.xpath("./td | ./th")
        end

        def row(node)
          "<w:tr>#{Ooxml.row_properties(css(node))}" \
            "#{cells(node).map { |td| cell(td) }.join}</w:tr>"
        end

        def cell(node)
          paras = node.xpath(".//p").map { |p| @paragraphs.xml(p) }
          paras << "<w:p/>" if paras.empty?
          "<w:tc><w:tcPr>#{cell_properties(node)}</w:tcPr>#{paras.join}</w:tc>"
        end

        def cell_properties(node)
          [width_xml(node), span_xml(node), Ooxml.cell_borders(css(node)),
           Ooxml.cell_margins(css(node)["padding"]), valign_xml(node)].join
        end

        def width_xml(node)
          width(node) or return ""
          "<w:tcW w:w=\"#{width(node)}\" w:type=\"dxa\"/>"
        end

        def span_xml(node)
          span(node) > 1 ? "<w:gridSpan w:val=\"#{span(node)}\"/>" : ""
        end

        def valign_xml(node)
          node["valign"] or return ""
          value = { "middle" => "center", "bottom" => "bottom" }
            .fetch(node["valign"], "top")
          "<w:vAlign w:val=\"#{value}\"/>"
        end

        def width(node)
          Ooxml.twips(css(node)["width"]) ||
            (node["width"] && (node["width"].to_i * TWIPS_PER_PIXEL))
        end

        def span(node)
          [node["colspan"].to_i, 1].max
        end

        def css(node)
          @paragraphs.declarations(node["style"])
        end
      end
    end
  end
end
