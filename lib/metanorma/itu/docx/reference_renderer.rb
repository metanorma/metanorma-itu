# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
  module Itu
    module Docx
      # A reference: its tag, then the reference at a tab stop, which stand
      # for the two columns of the legacy Word output.
      class ReferenceRenderer <
        Metanorma::Iso::Docx::Renderers::BibliographyRenderer
        private

        def render_formatted_ref(bibitem, para)
          attribute_value(bibitem, :biblio_tag) and
            para << Uniword::Wordprocessingml::Run
              .new(tab: Uniword::Wordprocessingml::Tab.new)
          ref = attribute_value(bibitem, :formatted_ref) ||
            attribute_value(bibitem, :formattedref)
          ref or return

          @inline_renderer.render(ref, para)
        end
      end
    end
  end
end
