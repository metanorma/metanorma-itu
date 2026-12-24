# frozen_string_literal: true

require "nokogiri"

module IsoDoc
  module Itu
    module Docx
      # The running header and footer texts of the body pages: the h2 and
      # f2 parts of the legacy html/header.html, filled with the document's
      # metadata.
      class RunningLines
        attr_reader :header, :footer

        def initialize(meta)
          html = Nokogiri::HTML(meta.render("header.html"))
          @header = part(html, "h2")
          @footer = part(html, "f2")
        end

        private

        # The text of the part, without the cached result of its page field:
        # the ISO adapter writes its own page number field.
        def part(html, id)
          div = html.at("//div[@id='#{id}']") or return ""
          div.xpath(".//span[contains(@style, 'mso-no-proof')]").each(&:remove)
          div.text.gsub(/[[:space:]]+/, " ").strip
        end
      end
    end
  end
end
