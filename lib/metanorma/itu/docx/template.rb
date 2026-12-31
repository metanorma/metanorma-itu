# frozen_string_literal: true

require "zip"
require_relative "ooxml"
require_relative "numbering"
require_relative "layout"

module Metanorma
  module Itu
    module Docx
      # Writes the Word template that the ISO DOCX adapter fills: the styles
      # and lists of ITU's legacy stylesheets, and three sections (cover,
      # front matter, body) with ITU's page setup. The ISO adapter reads the
      # front matter and body margins and the header and footer parts from
      # the second and third sections.
      class Template
        W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        NAMESPACES = "xmlns:w=\"#{W}\" xmlns:r=\"#{R}\"".freeze
        TYPES = "application/vnd.openxmlformats-officedocument.wordprocessingml"
        PACKAGE = "application/vnd.openxmlformats-package"
        PACKAGE_NS = "http://schemas.openxmlformats.org/package/2006"
        DECLARATION =
          %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n)

        CONTENT_TYPES = {
          "document" => "document.main", "styles" => "styles",
          "numbering" => "numbering", "settings" => "settings",
          "header1" => "header", "header2" => "header",
          "header3" => "header", "footer1" => "footer", "footer2" => "footer"
        }.freeze

        # The header and footer parts and their relationship ids.
        RUNNING = {
          header_even: ["header1", "rId10"],
          header_default: ["header2", "rId11"],
          header_first: ["header3", "rId12"],
          footer_even: ["footer1", "rId13"],
          footer_default: ["footer2", "rId14"],
        }.freeze

        # Styles that are Word's own rather than read from the stylesheets.
        CHARACTER_STYLES = {
          "Hyperlink" => "<w:color w:val=\"0000FF\"/><w:u w:val=\"single\"/>",
          "FootnoteReference" => "<w:vertAlign w:val=\"superscript\"/>",
          "InlineCode" => "<w:rFonts w:ascii=\"Courier New\" " \
                          "w:hAnsi=\"Courier New\" w:cs=\"Courier New\"/>",
        }.freeze

        CHARACTER_STYLE_NAMES = {
          "FootnoteReference" => "footnote reference",
        }.freeze

        # +running_lines+ holds the paragraphs of each part of RUNNING.
        def initialize(layout, running_lines)
          @layout = layout
          @running_lines = running_lines
          @stylesheet = layout.stylesheet
        end

        def write(path)
          Zip::File.open(path, create: true) do |zip|
            parts.each do |name, xml|
              zip.get_output_stream(name) { |out| out.write(DECLARATION, xml) }
            end
          end
          path
        end

        private

        def parts
          package_parts.merge(
            "word/document.xml" => document,
            "word/styles.xml" => styles,
            "word/numbering.xml" => Numbering.new(@stylesheet.lists).to_xml,
            "word/settings.xml" => "<w:settings #{NAMESPACES}>" \
                                   "<w:evenAndOddHeaders/></w:settings>",
          ).merge(running_parts)
        end

        def running_parts
          RUNNING.to_h do |key, (part, _)|
            element = key.start_with?("header") ? "hdr" : "ftr"
            ["word/#{part}.xml", "<w:#{element} #{NAMESPACES}>" \
                                 "#{@running_lines.fetch(key)}</w:#{element}>"]
          end
        end

        def package_parts
          {
            "[Content_Types].xml" => content_types,
            "_rels/.rels" => relationships([["rId1", "officeDocument",
                                             "word/document.xml"]]),
            "word/_rels/document.xml.rels" => document_rels,
          }
        end

        def content_types
          defaults = [["rels", "#{PACKAGE}.relationships+xml"],
                      ["xml", "application/xml"]].map do |extension, type|
            "<Default Extension=\"#{extension}\" ContentType=\"#{type}\"/>"
          end
          overrides = CONTENT_TYPES.map do |part, type|
            "<Override PartName=\"/word/#{part}.xml\" " \
              "ContentType=\"#{TYPES}.#{type}+xml\"/>"
          end
          "<Types xmlns=\"#{PACKAGE_NS}/content-types\">" \
            "#{defaults.join}#{overrides.join}</Types>"
        end

        def relationships(list)
          rels = list.map do |id, type, target|
            "<Relationship Id=\"#{id}\" Type=\"#{R}/#{type}\" " \
              "Target=\"#{target}\"/>"
          end
          "<Relationships xmlns=\"#{PACKAGE_NS}/relationships\">" \
            "#{rels.join}</Relationships>"
        end

        def document_rels
          relationships([["rId1", "styles", "styles.xml"],
                         ["rId2", "numbering", "numbering.xml"],
                         ["rId3", "settings", "settings.xml"]] +
                        RUNNING.map do |key, (part, rid)|
                          [rid, key.to_s.split("_").first, "#{part}.xml"]
                        end)
        end

        def document
          cover = section(:cover, running: false)
          front = section(:front, running: true)
          "<w:document #{NAMESPACES}><w:body>" \
            "<w:p><w:pPr>#{cover}</w:pPr></w:p>" \
            "<w:p><w:pPr>#{front}</w:pPr></w:p>" \
            "<w:p/>#{section(:body, running: true)}</w:body></w:document>"
        end

        def section(name, running:)
          refs = running ? running_references : ""
          margins = @layout.margins(name).map { |k, v| "w:#{k}=\"#{v}\"" }
          "<w:sectPr>#{refs}<w:pgSz w:w=\"#{@layout.page_width}\" " \
            "w:h=\"#{@layout.page_height}\"/>" \
            "<w:pgMar #{margins.join(' ')}/></w:sectPr>"
        end

        def running_references
          RUNNING.map do |key, (_, rid)|
            kind, type = key.to_s.split("_")
            "<w:#{kind}Reference w:type=\"#{type}\" r:id=\"#{rid}\"/>"
          end.join
        end

        def styles
          paragraphs = @stylesheet.styles.map do |id, style|
            paragraph_style(id, style)
          end
          chars = CHARACTER_STYLES.map { |id, rpr| character_style(id, rpr) }
          "<w:styles #{NAMESPACES}>#{defaults}" \
            "#{paragraphs.join}#{chars.join}</w:styles>"
        end

        def defaults
          body = Ooxml.fonts(@layout.fonts[:bodyfont])
          size = Ooxml.size(@layout.fonts[:normalfontsize])
          "<w:docDefaults><w:rPrDefault><w:rPr>#{body}#{size}" \
            "<w:lang w:val=\"en-GB\"/></w:rPr></w:rPrDefault></w:docDefaults>"
        end

        def paragraph_style(id, style)
          css = Ooxml.expand(style[:declarations])
          clear_inherited_tabs(id, css)
          default = id == "Normal" ? " w:default=\"1\"" : ""
          based = id == "Normal" ? "" : "<w:basedOn w:val=\"Normal\"/>"
          "<w:style w:type=\"paragraph\" w:styleId=\"#{id}\"#{default}>" \
            "<w:name w:val=\"#{Ooxml.escape(style[:name])}\"/>#{based}" \
            "<w:qFormat/><w:pPr>#{Ooxml.paragraph_properties(css)}</w:pPr>" \
            "<w:rPr>#{Ooxml.run_properties(css)}</w:rPr></w:style>"
        end

        # A tab-stops declaration replaces the stops of the parent style,
        # where Word adds a style's stops to those it inherits.
        def clear_inherited_tabs(id, css)
          return if id == "Normal" || css["tab-stops"].nil?

          extra = normal_tabs - css["tab-stops"].split
          cleared = extra.map { |stop| "clear #{stop} " }.join
          css["tab-stops"] = "#{cleared}left #{css['tab-stops']}"
        end

        def normal_tabs
          @normal_tabs ||= @stylesheet.styles.dig("Normal", :declarations)
            .to_h["tab-stops"].to_s.split
        end

        def character_style(id, properties)
          name = CHARACTER_STYLE_NAMES.fetch(id, id)
          "<w:style w:type=\"character\" w:styleId=\"#{id}\">" \
            "<w:name w:val=\"#{name}\"/><w:rPr>#{properties}</w:rPr></w:style>"
        end
      end
    end
  end
end
