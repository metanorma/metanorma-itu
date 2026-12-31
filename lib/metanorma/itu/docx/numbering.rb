# frozen_string_literal: true

require_relative "ooxml"

module Metanorma
  module Itu
    module Docx
      # word/numbering.xml from the @list rules of the legacy stylesheets.
      # List +n+ of the stylesheet (l3 and so on) becomes numId n + 1.
      class Numbering
        NAMESPACES = "xmlns:w=\"http://schemas.openxmlformats.org/" \
                     "wordprocessingml/2006/main\""
        FORMATS = { "alpha-lower" => "lowerLetter",
                    "alpha-upper" => "upperLetter",
                    "roman-lower" => "lowerRoman",
                    "roman-upper" => "upperRoman",
                    "bullet" => "bullet" }.freeze
        BULLET = "–"

        def self.num_id(list)
          list + 1
        end

        def initialize(lists)
          @lists = lists
        end

        def to_xml
          abstracts = @lists.keys.sort.map { |n| abstract(n) }
          nums = @lists.keys.sort.map do |n|
            "<w:num w:numId=\"#{self.class.num_id(n)}\">" \
              "<w:abstractNumId w:val=\"#{n}\"/></w:num>"
          end
          "<w:numbering #{NAMESPACES}>#{abstracts.join}#{nums.join}" \
            "</w:numbering>"
        end

        private

        def abstract(number)
          levels = (1..9).map { |depth| level(number, depth) }
          "<w:abstractNum w:abstractNumId=\"#{number}\">" \
            "#{levels.join}</w:abstractNum>"
        end

        def level(number, depth)
          levels = @lists.fetch(number, {})
          css = Ooxml.expand(levels[depth] || [])
          format = list_format(levels, css)
          "<w:lvl w:ilvl=\"#{depth - 1}\"><w:start w:val=\"1\"/>" \
            "<w:numFmt w:val=\"#{format}\"/>#{suffix(css)}" \
            "<w:lvlText w:val=\"#{level_text(format, css, depth)}\"/>" \
            "<w:lvlJc w:val=\"left\"/>" \
            "<w:pPr>#{level_indent(css, depth)}</w:pPr>" \
            "#{level_font(format, css)}</w:lvl>"
        end

        # A bulleted list stays bulleted at the levels it does not define.
        def list_format(levels, css)
          own = css["mso-level-number-format"]
          first = Ooxml.expand(levels[1] || [])["mso-level-number-format"]
          FORMATS.fetch(own || (first == "bullet" ? first : nil), "decimal")
        end

        def suffix(css)
          case css["mso-level-suffix"]
          when "space" then "<w:suff w:val=\"space\"/>"
          when "none" then "<w:suff w:val=\"nothing\"/>"
          else ""
          end
        end

        def level_text(format, css, depth)
          text = css["mso-level-text"].to_s.delete_prefix('"')
            .delete_suffix('"').delete("\\")
          return Ooxml.escape(text) unless text.empty?

          format == "bullet" ? BULLET : "%#{depth}."
        end

        def level_indent(css, depth)
          left = Ooxml.twips(css["margin-left"]) || (depth * 794)
          first = Ooxml.twips(css["text-indent"]) || -794
          "<w:ind w:left=\"#{left}\" w:hanging=\"#{-first}\"/>"
        end

        def level_font(format, css)
          return "" unless format == "bullet" && css["font-family"]

          name = Ooxml.escape(Ooxml.font_name(css["font-family"]))
          "<w:rPr><w:rFonts w:ascii=\"#{name}\" w:hAnsi=\"#{name}\" " \
            "w:hint=\"default\"/></w:rPr>"
        end
      end
    end
  end
end
