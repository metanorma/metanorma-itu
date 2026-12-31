# frozen_string_literal: true

require "moxml"
require_relative "ooxml"

module Metanorma
  module Itu
    module Docx
      # The warning on an unpublished document (CAUTION! PREPUBLISHED ...),
      # which Presentation XML holds in the legal statement and the title
      # page shows in a box: taken out of the document.
      class DraftWarning
        MARK = "draft-warning"

        # The document without the warning, as XML.
        attr_reader :document

        # The warning's title and paragraphs, each as [class, text].
        attr_reader :paragraphs

        def initialize(xml)
          @document = xml
          @paragraphs = []
          extract if xml.include?("\"#{MARK}\"")
        end

        private

        def extract
          doc = Moxml.parse(@document, strict: false)
          clause = doc.at("//*[local-name()='boilerplate']" \
                          "//*[@anchor='#{MARK}' or @id='#{MARK}']") or return
          @paragraphs = read(clause)
          clause.remove
          @document = Ooxml.unindented(doc)
        end

        def read(clause)
          title = clause.at("./*[local-name()='fmt-title']") ||
            clause.at("./*[local-name()='title']")
          paras = clause.xpath("./*[local-name()='p']")
          [["draftwarningHdr", title], *paras.map { |p| ["boilerplate", p] }]
            .filter_map { |name, node| node && [name, node.text.strip] }
        end
      end
    end
  end
end
