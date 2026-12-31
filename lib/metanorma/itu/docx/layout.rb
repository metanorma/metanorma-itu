# frozen_string_literal: true

require_relative "ooxml"
require_relative "stylesheet"

module Metanorma
  module Itu
    module Docx
      # ITU's Word design: the page size and margins of the cover, front
      # matter and body (the @page WordSection1-3 rules of html/itu.scss),
      # the fonts the legacy Word converter set, and the stylesheets.
      class Layout
        HTML = File.join(__dir__, "..", "presentation", "html")
        STYLESHEETS = %w[wordstyle.scss itu.scss].freeze
        PAGES = { cover: "WordSection1", front: "WordSection2",
                  body: "WordSection3" }.freeze

        # The unordered and ordered lists of the legacy converter
        # (ulstyle l3, olstyle l2).
        UNORDERED_LIST = 3
        ORDERED_LIST = 2

        attr_reader :script, :doctype

        # +doctype+ is the doctype as the stylesheets' Liquid conditions
        # name it ("Recommendation", "Resolution", "Service Publication").
        def initialize(script: "Latn", doctype: nil)
          @script = script
          @doctype = doctype
        end

        def stylesheet
          @stylesheet ||= Stylesheet.new(
            STYLESHEETS.map { |f| File.join(HTML, f) }, fonts,
            { doctype: doctype }
          )
        end

        # The SCSS variables the legacy converter passed to the stylesheets.
        def fonts
          roman = '"Times New Roman",serif'
          body = hans? ? '"Source Han Sans",serif' : roman
          head = hans? ? '"Source Han Sans",sans-serif' : roman
          { bodyfont: body, headerfont: head,
            monospacefont: '"Courier New",monospace',
            normalfontsize: "12.0pt", footnotefontsize: "11.0pt",
            smallerfontsize: "11.0pt", monospacefontsize: "10.0pt" }
        end

        # The number format and start of the pages of +section+, as the ISO
        # section manager takes them; empty if they run on.
        def page_numbers(section)
          numbers = page(section)["mso-page-numbers"].to_s.split
          { format: numbers.include?("roman-lower") ? "lowerRoman" : nil,
            start: numbers.last&.to_i }.compact
        end

        # Whether the first page of +section+ has a header and footer of its
        # own.
        def title_page?(section)
          page(section)["mso-title-page"] == "yes"
        end

        def page_width
          page_size(:body).first
        end

        def page_height
          page_size(:body).last
        end

        # +section+ is :cover, :front or :body.
        def margins(section)
          css = page(section)
          sides = Ooxml.margins(css.fetch("margin", "2.0cm"))
          edges = %i[top right bottom left].to_h do |side|
            [side, twips(sides["margin-#{side}"])]
          end
          edges.merge(header: twips(css["mso-header-margin"] || "1.0cm"),
                      footer: twips(css["mso-footer-margin"] || "1.0cm"),
                      gutter: 0)
        end

        def text_width(section = :body)
          m = margins(section)
          page_width - m[:left] - m[:right]
        end

        def text_height(section = :body)
          m = margins(section)
          page_height - m[:top] - m[:bottom]
        end

        private

        def hans?
          script == "Hans"
        end

        def twips(value)
          Ooxml.twips(value) || 0
        end

        def page(section)
          stylesheet.pages[PAGES.fetch(section)].to_h
        end

        def page_size(section)
          width, height = page(section).fetch("size", "21.0cm 842.0pt").split
          [twips(width), twips(height)]
        end
      end
    end
  end
end
