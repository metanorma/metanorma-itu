# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
  module Itu
    module Docx
      # The boilerplate statements, each where the intro page has its box:
      # their titles and the copyright line centred, with room between them.
      class BoilerplateRenderer < Metanorma::Iso::Docx::BoilerplateRenderer
        # Empty paragraphs between two statements, as in the legacy output.
        GAP = 3

        # +kind+ is "legal", "license" or "copyright".
        def render_statement(kind, boilerplate, doc)
          statements = boilerplate &&
            Array(boilerplate.public_send(:"#{kind}_statement"))
          return if statements.nil? || statements.empty?

          gap(doc) if @written
          @written = true
          @title_due = kind == "copyright"
          walk_statements(statements, doc, :copyright_hdr, :copyright)
        end

        private

        def gap(doc)
          GAP.times { doc << spacer_paragraph }
        end

        # The copyright statement has no title: its first line stands for it.
        def render_paragraph(content, doc, style_key)
          style_key = :copyright_hdr if @title_due
          @title_due = false
          super
        end
      end
    end
  end
end
