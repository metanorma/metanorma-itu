# frozen_string_literal: true

require "moxml"
require "uniword"
require_relative "layout_table"
require_relative "ooxml"
require_relative "paragraphs"

module Metanorma
  module Itu
    module Docx
      # The ITU title page and intro page: the legacy html/word_itu_titlepage
      # .html (word_itu_titlepage_sp.html for service publications) and
      # html/word_itu_intro.html, filled with the document's metadata, their
      # paragraphs, pictures and layout tables carried into
      # WordprocessingML with their styles and direct formatting.
      # Contributions have neither.
      class Cover
        W = Paragraphs::W
        EMU_PER_TWIP = 635
        # Holds the pictures placed on the page, taking no room itself.
        ANCHOR = "<w:p xmlns:w=\"#{W}\"><w:pPr><w:spacing w:before=\"0\" " \
                 "w:after=\"0\" w:line=\"20\" w:lineRule=\"exact\"/>" \
                 "</w:pPr></w:p>".freeze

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

        def initialize(meta, layout)
          @meta = meta
          @layout = layout
          @paragraphs = Paragraphs.new(layout.stylesheet,
                                       picture: method(:inline_picture))
        end

        # Adds the title page to +doc+; nil if the document has none.
        def render(doc)
          add_page(doc, self.class.template(@meta.doctype))
        end

        # Adds the intro page to +doc+; nil if the document has none. Its
        # boxes (summary, history, keywords, boilerplate) are the document's
        # own sections: the block writes the one it is given the id of.
        def render_intro(doc, &)
          add_page(doc, self.class.intro_template(@meta.doctype), &)
        end

        private

        # The template added, or nil.
        def add_page(doc, template, &)
          template or return
          @doc = doc
          # html4: the libxml2 reading of the Word HTML template, where a
          # self-closing non-void element (<div class="draft-warning"/>) is
          # an empty element, not an open one.
          html = Moxml.new.parse_html(@meta.render(template), mode: :html4)
          add_draft_warning(html)
          add_placed_pictures(html)
          add_blocks(html.at("//body") || html, &)
          template
        end

        def add_blocks(node, &box)
          node.element_children.each do |child|
            case child.name
            when "p" then @doc << @paragraphs.paragraph(child)
            when "table"
              @doc << LayoutTable.new(child, @paragraphs).to_model
            when "div" then add_box(child, &box)
            end
          end
        end

        def add_box(div, &box)
          box&.call(div["id"]) if div["id"]
          add_blocks(div, &box)
        end

        # The warning on an unpublished document stands in a box of the
        # title page.
        def add_draft_warning(html)
          box = html.at("//div[@class='draft-warning']") or return
          box.children = @meta.draft_warning.map do |css_class, text|
            "<p class=\"#{css_class}\">#{Ooxml.escape(text)}</p>"
          end.join
        end

        # The pictures the template places at a point of the page (the
        # band down the left side), behind the text. They hang on a
        # paragraph of their own: in a table row of exact height, Word cuts
        # a picture off.
        def add_placed_pictures(html)
          shapes = html.xpath("//*[name()='v:shape']")
            .select { |shape| placed?(shape) && image(shape) }
          shapes.empty? and return
          para = Uniword::Wordprocessingml::Paragraph.from_xml(ANCHOR)
          shapes.each { |shape| para.runs << placed_picture(shape) }
          @doc << para
        end

        def placed?(shape)
          css(shape)["position"] == "absolute"
        end

        # The shape's margins count from the text's top left corner.
        def placed_picture(shape)
          drawing = Uniword::Builder::ImageBuilder.create_floating(
            @doc, image(shape), **size(shape), **position(shape),
            wrap: :none, behind_text: true
          )
          anchor_to_page(drawing.anchor)
          Uniword::Wordprocessingml::Run.new.tap { |r| r.drawings << drawing }
        end

        def position(shape)
          margins = @layout.margins(:cover)
          { pos_x: offset(shape, "margin-left", margins[:left]),
            pos_y: offset(shape, "margin-top", margins[:top]) }
        end

        def anchor_to_page(anchor)
          anchor.position_h.relative_from = "page"
          anchor.position_v.relative_from = "page"
          anchor.effect_extent =
            Uniword::WpDrawing::EffectExtent.new(l: 0, t: 0, r: 0, b: 0)
        end

        def offset(shape, key, margin)
          (margin + (Ooxml.twips(css(shape)[key]) || 0)) * EMU_PER_TWIP
        end

        def inline_picture(shape)
          return "" if placed?(shape) || image(shape).nil?

          Uniword::Builder::ImageBuilder
            .create_run(@doc, image(shape), **size(shape)).to_xml
        end

        def size(shape)
          %w[width height].to_h do |side|
            [side.to_sym, Ooxml.twips(css(shape)[side]) * EMU_PER_TWIP]
          end.merge(alt_text: "")
        end

        def image(shape)
          path = shape.at("./*[name()='v:imagedata']")&.[]("src")
          path if path && File.exist?(path)
        end

        def css(shape)
          @paragraphs.declarations(shape["style"])
        end
      end
    end
  end
end
