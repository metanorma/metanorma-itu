# frozen_string_literal: true

require "nokogiri"
require "uniword"
require_relative "ooxml"
require_relative "paragraphs"

module IsoDoc
  module Itu
    module Docx
      # The ITU title page and intro page: the legacy html/word_itu_titlepage
      # .html (word_itu_titlepage_sp.html for service publications) and
      # html/word_itu_intro.html, filled with the document's metadata, their
      # paragraphs and layout tables carried into WordprocessingML with
      # their styles and direct formatting. Contributions have neither.
      class Cover
        W = Paragraphs::W

        def self.template(doctype)
          case doctype
          when "contribution" then nil
          when "service-publication" then "word_itu_titlepage_sp.html"
          else "word_itu_titlepage.html"
          end
        end

        def self.intro_template(doctype)
          doctype == "contribution" ? nil : "word_itu_intro.html"
        end

        def initialize(meta, stylesheet)
          @meta = meta
          @paragraphs = Paragraphs.new(stylesheet)
        end

        # Adds the title page to +doc+; nil if the document has none.
        def render(doc)
          add_page(doc, self.class.template(@meta.doctype))
        end

        # Adds the intro page (summary, keywords, how to reach the
        # Recommendation) to +doc+; nil if the document has none.
        def render_intro(doc)
          add_page(doc, self.class.intro_template(@meta.doctype))
        end

        private

        # The template added, or nil.
        def add_page(doc, template)
          template or return
          html = Nokogiri::HTML(@meta.render(template))
          blocks(html.at("//body") || html).each { |block| doc << block }
          template
        end

        def blocks(node)
          node.element_children.flat_map do |child|
            case child.name
            when "p" then [@paragraphs.paragraph(child)]
            when "table" then [table(child)]
            when "div" then blocks(child)
            else []
            end
          end
        end

        # The layout table, without borders, its cells keeping their width.
        def table(node)
          rows = node.xpath("./tr | ./tbody/tr").map { |tr| row(tr) }
          xml = "<w:tbl xmlns:w=\"#{W}\"><w:tblPr><w:tblW w:w=\"0\" " \
                "w:type=\"auto\"/><w:tblLayout w:type=\"fixed\"/></w:tblPr>" \
                "#{rows.join}</w:tbl>"
          Uniword::Wordprocessingml::Table.from_xml(xml)
        end

        def row(node)
          cells = node.xpath("./td | ./th").map { |td| cell(td) }
          "<w:tr>#{cells.join}</w:tr>"
        end

        def cell(node)
          paras = node.xpath(".//p").map { |p| @paragraphs.xml(p) }
          paras << "<w:p/>" if paras.empty?
          "<w:tc><w:tcPr>#{cell_properties(node)}</w:tcPr>#{paras.join}</w:tc>"
        end

        def cell_properties(node)
          width = Ooxml.twips(@paragraphs.declarations(node["style"])["width"])
          span = node["colspan"].to_i
          [width && "<w:tcW w:w=\"#{width}\" w:type=\"dxa\"/>",
           span > 1 && "<w:gridSpan w:val=\"#{span}\"/>",
           node["valign"] && "<w:vAlign w:val=\"#{valign(node)}\"/>"]
            .compact.join
        end

        def valign(node)
          { "middle" => "center", "bottom" => "bottom" }
            .fetch(node["valign"], "top")
        end
      end
    end
  end
end
