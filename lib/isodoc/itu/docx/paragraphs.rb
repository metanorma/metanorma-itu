# frozen_string_literal: true

require "uniword"
require_relative "ooxml"

module IsoDoc
  module Itu
    module Docx
      # Carries an HTML or Presentation XML paragraph into WordprocessingML:
      # its class as the paragraph style (the legacy Word output's class
      # names are the style ids), its inline style as direct formatting, and
      # bold, italic, line breaks and tabs in its runs.
      class Paragraphs
        W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        INLINE = { "b" => { "font-weight" => "bold" },
                   "strong" => { "font-weight" => "bold" },
                   "i" => { "font-style" => "italic" },
                   "em" => { "font-style" => "italic" },
                   "u" => { "text-decoration" => "underline" } }.freeze
        RUN_CSS = %w[font-family font-size font-weight font-style color
                     text-transform font-variant text-decoration].freeze
        # Elements written as a run of their own.
        BREAKS = { "br" => "<w:r><w:br/></w:r>",
                   "tab" => "<w:r><w:tab/></w:r>" }.freeze

        def initialize(stylesheet)
          @stylesheet = stylesheet
        end

        # With +runs: false+, the paragraph's style and properties alone,
        # for a caller that writes the content itself.
        def paragraph(node, runs: true)
          Uniword::Wordprocessingml::Paragraph.from_xml(xml(node, runs: runs))
        end

        def xml(node, runs: true)
          css = declarations(node["style"])
          css["text-align"] ||= node["align"] if node["align"]
          "<w:p xmlns:w=\"#{W}\"><w:pPr><w:pStyle " \
            "w:val=\"#{style_id(node['class'])}\"/>" \
            "#{Ooxml.paragraph_properties(Ooxml.expand(css))}</w:pPr>" \
            "#{runs(node, {}).join if runs}</w:p>"
        end

        def declarations(style)
          style.to_s.split(";").each_with_object({}) do |declaration, css|
            key, value = declaration.split(":", 2)
            css[key.strip] = value.strip if value && !key.strip.empty?
          end
        end

        private

        def style_id(css_class)
          return "Normal" if css_class.nil? || css_class == "MsoNormal"

          id = css_class.delete_prefix("Mso")
          @stylesheet.styles.key?(id) ? id : "Normal"
        end

        # The runs of +node+, each with the formatting it inherits.
        def runs(node, inherited)
          node.children.flat_map { |child| child_runs(child, inherited) }
        end

        # Office-namespaced elements (o:p, v:shape) carry no text of the
        # document.
        def child_runs(child, inherited)
          return text_run(child.text, inherited) if child.text?
          return [BREAKS[child.name]] if BREAKS.key?(child.name)
          return [] unless child.element? && !child.name.include?(":")

          runs(child, inherited.merge(inline(child)))
        end

        def inline(node)
          css = INLINE.fetch(node.name, {})
          css.merge(declarations(node["style"]).slice(*RUN_CSS))
        end

        def text_run(text, css)
          text = text.gsub(/[[:space:]&&[^ ]]+/, " ")
          return [] if text.strip.empty? && !text.include?(" ")

          properties = Ooxml.run_properties(css)
          rpr = properties.empty? ? "" : "<w:rPr>#{properties}</w:rPr>"
          ["<w:r>#{rpr}<w:t xml:space=\"preserve\">" \
           "#{Ooxml.escape(text)}</w:t></w:r>"]
        end
      end
    end
  end
end
