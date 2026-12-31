# frozen_string_literal: true

require "moxml"
require_relative "ooxml"

module Metanorma
  module Itu
    module Docx
      # Presentation XML leaves the number out of the label of an ordered
      # list that has no place in the numbering of cross-references (a list
      # in a note): ")" for "a)". The legacy output did not show it, for
      # Word numbered its lists. Fills such labels in.
      class ListLabels
        EMPTY = /<semx element="autonum"[^<>]*(?:\/>|><\/semx>)/
        LABEL = "./*[local-name()='fmt-name']" \
                "/*[local-name()='semx'][@element='autonum'][not(node())]"
        ROMAN = { 1000 => "m", 900 => "cm", 500 => "d", 400 => "cd",
                  100 => "c", 90 => "xc", 50 => "l", 40 => "xl", 10 => "x",
                  9 => "ix", 5 => "v", 4 => "iv", 1 => "i" }.freeze

        # +xml+ with every list item's label complete.
        def self.fill(xml)
          return xml unless xml.match?(EMPTY)

          doc = Moxml.parse(xml, strict: false)
          doc.xpath("//*[local-name()='ol']").each { |list| new(list).fill }
          Ooxml.unindented(doc)
        end

        def initialize(list)
          @list = list
          @first = [list["start"].to_i, 1].max
        end

        def fill
          @list.xpath("./*[local-name()='li']").each_with_index do |item, i|
            item.at(LABEL)&.content = number(@first + i)
          end
        end

        private

        def number(position)
          case @list["type"]
          when "arabic" then position.to_s
          when "roman" then roman(position)
          when "roman_upper" then roman(position).upcase
          when "alphabet_upper" then letters(position).upcase
          else letters(position)
          end
        end

        def letters(position)
          ("a"..).lazy.drop(position - 1).first
        end

        def roman(position)
          ROMAN.reduce(+"") do |text, (value, digits)|
            count, position = position.divmod(value)
            text << (digits * count)
          end
        end
      end
    end
  end
end
