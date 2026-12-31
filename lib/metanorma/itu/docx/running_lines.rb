# frozen_string_literal: true

require "moxml"
require_relative "paragraphs"

module Metanorma
  module Itu
    module Docx
      # The running headers and footers: the parts of the legacy
      # html/header.html that the @page rules name, filled with the
      # document's metadata, their tabs and page number fields kept. The
      # front matter and body parts (ef2 and ef3, f2 and f3) are the same,
      # so both sections share one set.
      class RunningLines
        PARTS = { header_even: "eh2", header_default: "h2",
                  header_first: "fh2", footer_even: "ef2",
                  footer_default: "f2" }.freeze

        # A PAGE field as Word writes it to HTML: its marks in conditional
        # comments, the page number cached between them.
        MARK = "<!--\\[if\\ssupportFields\\]>(?:(?!-->).)*"
        FIELD = /#{MARK}field-begin(?:(?!-->).)*-->.*?
                 #{MARK}field-end(?:(?!-->).)*-->/mx

        def initialize(meta, stylesheet)
          # html4: the libxml2 reading of the Word HTML template.
          @html = Moxml.new.parse_html(with_fields(meta.render("header.html")),
                                       mode: :html4)
          @paragraphs = Paragraphs.new(stylesheet)
        end

        # The paragraphs of each part, as WordprocessingML.
        def to_h
          PARTS.transform_values do |id|
            paras = @html.xpath("//div[@id='#{id}']//p")
            paras.each { |p| squeeze(p) }
            paras.map { |p| @paragraphs.xml(p) }.join
          end
        end

        private

        def with_fields(html)
          html.gsub(FIELD) do |field|
            style = "font-weight:normal" if
              field.match?(/font-weight:\s*normal/)
            "<page style='#{style}'></page>"
          end
        end

        # Line breaks of the template and gaps its empty conditions leave
        # are not spaces of the text, nor is a space next to a tab.
        def squeeze(para)
          para.xpath(".//text()").each do |text|
            words = text.content.gsub(/[ \t\r\n]+/, " ")
            words = words.rstrip if tab?(text.next)
            words = words.lstrip if tab?(text.previous)
            text.content = words
          end
        end

        def tab?(node)
          node&.element? && node["style"].to_s.include?("mso-tab-count")
        end
      end
    end
  end
end
