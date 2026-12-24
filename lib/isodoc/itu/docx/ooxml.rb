# frozen_string_literal: true

module IsoDoc
  module Itu
    module Docx
      # Turns the CSS declarations of a Word stylesheet rule into the
      # paragraph and run properties of WordprocessingML. Follows the IEEE
      # adapter's reading of the same Word CSS (metanorma-ieee#911).
      module Ooxml
        TWIPS = { "pt" => 20.0, "in" => 1440.0, "cm" => 567.0,
                  "mm" => 56.7 }.freeze
        ALIGNMENT = { "left" => "left", "right" => "right",
                      "center" => "center", "justify" => "both" }.freeze
        NAMED_COLORS = { "white" => "FFFFFF", "black" => "000000",
                         "green" => "008000", "gray" => "808080" }.freeze
        BORDERS = { "solid" => "single", "double" => "double",
                    "dotted" => "dotted", "dashed" => "dashed" }.freeze
        SIDES = %w[top left bottom right].freeze
        # A position of tab-stops, after its alignment and leader.
        TAB_STOP = /((?:[a-z]+\s+)*)(-?[\d.]+(?:pt|in|cm|mm))/

        module_function

        def twips(value)
          number, unit = value.to_s.match(/\A(-?[\d.]+)(pt|in|cm|mm)?\z/)
            &.captures
          return unless number

          (number.to_f * TWIPS.fetch(unit, 20.0)).round
        end

        # +node+ as XML without Nokogiri's indentation, which would add
        # white space to the text of inline elements.
        def unindented(node)
          node.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
        end

        def escape(text)
          text.to_s.encode(xml: :text).gsub('"', "&quot;")
        end

        # Expands the margin shorthand, keeping declaration order.
        def expand(declarations)
          declarations.each_with_object({}) do |(key, value), css|
            next css[key] = value unless key == "margin"

            css.merge!(margins(value))
          end
        end

        def margins(shorthand)
          top, right, bottom, left = shorthand.split
          right ||= top
          { "margin-top" => top, "margin-right" => right,
            "margin-bottom" => bottom || top, "margin-left" => left || right }
        end

        # +num+ is [numId, level] for a list paragraph, or nil.
        def paragraph_properties(css, num: nil)
          [
            toggle(css, "page-break-after", "avoid", "<w:keepNext/>"),
            toggle(css, "page-break-before", "always", "<w:pageBreakBefore/>"),
            numbering(num), tabs(css["tab-stops"]), spacing(css),
            indent(css), alignment(css), outline(css)
          ].join
        end

        def toggle(css, key, value, xml)
          css[key] == value ? xml : ""
        end

        def numbering(num)
          num or return ""

          "<w:numPr><w:ilvl w:val=\"#{num[1]}\"/>" \
            "<w:numId w:val=\"#{num[0]}\"/></w:numPr>"
        end

        # tab-stops is a list of positions. An alignment holds for the
        # positions after it up to the next one; a leader for its position.
        def tabs(value)
          align = "left"
          stops = value.to_s.scan(TAB_STOP).filter_map do |words, position|
            words = words.split
            align = (words - ["dotted"]).last || align
            tab(align, words.include?("dotted"), twips(position))
          end
          stops.empty? ? "" : "<w:tabs>#{stops.join}</w:tabs>"
        end

        def tab(align, dotted, position)
          leader = " w:leader=\"dot\"" if dotted
          "<w:tab w:val=\"#{align}\"#{leader} w:pos=\"#{position}\"/>"
        end

        def spacing(css)
          attrs = []
          before = twips(css["margin-top"]) and
            attrs << "w:before=\"#{before}\""
          after = twips(css["margin-bottom"]) and
            attrs << "w:after=\"#{after}\""
          attrs << line_spacing(css)
          attrs.compact.empty? ? "" : "<w:spacing #{attrs.compact.join(' ')}/>"
        end

        def line_spacing(css)
          line = css["line-height"] or return
          if line.end_with?("%")
            "w:line=\"#{(line.to_f * 2.4).round}\" w:lineRule=\"auto\""
          elsif line.match?(/\A[\d.]+(pt|cm|mm|in)\z/) && (value = twips(line))
            exact = css["mso-line-height-rule"] == "exactly"
            "w:line=\"#{value}\" w:lineRule=\"#{exact ? 'exact' : 'atLeast'}\""
          end
        end

        def indent(css)
          sides = { "left" => "margin-left", "right" => "margin-right" }
          attrs = sides.filter_map do |side, key|
            value = twips(css[key]) and "w:#{side}=\"#{value}\""
          end
          attrs << first_line(css["text-indent"])
          attrs.compact.empty? ? "" : "<w:ind #{attrs.compact.join(' ')}/>"
        end

        def first_line(value)
          first = twips(value) or return
          return "w:hanging=\"#{-first}\"" if first.negative?

          "w:firstLine=\"#{first}\""
        end

        def alignment(css)
          value = ALIGNMENT[css["text-align"]] or return ""
          "<w:jc w:val=\"#{value}\"/>"
        end

        def outline(css)
          level = css["mso-outline-level"] or return ""
          "<w:outlineLvl w:val=\"#{level.to_i - 1}\"/>"
        end

        def run_properties(css)
          [
            fonts(css["font-family"]), emphasis(css),
            color(css["color"]), letter_spacing(css["letter-spacing"]),
            size(css["font-size"]),
            toggle(css, "text-decoration", "underline",
                   "<w:u w:val=\"single\"/>")
          ].join
        end

        def emphasis(css)
          [
            toggle(css, "font-weight", "bold", "<w:b/><w:bCs/>"),
            toggle(css, "font-weight", "normal", "<w:b w:val=\"0\"/>"),
            toggle(css, "font-style", "italic", "<w:i/><w:iCs/>"),
            toggle(css, "text-transform", "uppercase", "<w:caps/>"),
            toggle(css, "font-variant", "small-caps", "<w:smallCaps/>"),
          ].join
        end

        def fonts(family)
          name = font_name(family)
          return "" if name.empty?

          name = escape(name)
          "<w:rFonts w:ascii=\"#{name}\" w:hAnsi=\"#{name}\" " \
            "w:eastAsia=\"#{name}\" w:cs=\"#{name}\"/>"
        end

        def font_name(family)
          family.to_s.split(",").first.to_s.delete("\"'").strip
        end

        def color(value)
          hex = NAMED_COLORS[value] || value.to_s[/\A#(\h{6})\z/, 1]
          hex ? "<w:color w:val=\"#{hex}\"/>" : ""
        end

        def letter_spacing(value)
          spacing = twips(value) or return ""
          "<w:spacing w:val=\"#{spacing}\"/>"
        end

        # The borders a table cell declares, "border" setting all four
        # sides and a side's own declaration overriding it.
        def cell_borders(css)
          borders = SIDES.filter_map do |side|
            border(side, css["mso-border-#{side}-alt"] ||
              css["border-#{side}"] || css["border"])
          end
          borders.empty? ? "" : "<w:tcBorders>#{borders.join}</w:tcBorders>"
        end

        def border(side, value)
          words = value.to_s.split
          line = words.filter_map { |w| BORDERS[w] }.first or return
          width = words.filter_map { |w| twips(w) }.first || 10
          "<w:#{side} w:val=\"#{line}\" w:sz=\"#{(width * 0.4).round}\" " \
            "w:space=\"0\" w:color=\"auto\"/>"
        end

        # The cell margins of the CSS padding shorthand.
        def cell_margins(padding)
          padding or return ""

          css = margins(padding)
          sides = SIDES.map do |side|
            "<w:#{side} w:w=\"#{twips(css["margin-#{side}"]) || 0}\" " \
              "w:type=\"dxa\"/>"
          end
          "<w:tcMar>#{sides.join}</w:tcMar>"
        end

        def row_properties(css)
          height = twips(css["height"])
          rule = css["mso-height-rule"] == "exactly" ? "exact" : "atLeast"
          properties = [
            toggle(css, "page-break-inside", "avoid", "<w:cantSplit/>"),
            height && "<w:trHeight w:val=\"#{height}\" w:hRule=\"#{rule}\"/>",
          ].compact.join
          properties.empty? ? "" : "<w:trPr>#{properties}</w:trPr>"
        end

        def size(value)
          points = value.to_s[/\A([\d.]+)pt\z/, 1] or return ""
          half = (points.to_f * 2).round
          "<w:sz w:val=\"#{half}\"/><w:szCs w:val=\"#{half}\"/>"
        end
      end
    end
  end
end
