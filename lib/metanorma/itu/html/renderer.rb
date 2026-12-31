# frozen_string_literal: true

require "metanorma/itu/document"

module Metanorma
  module Itu
    module Html
      # ITU documents render iso-style; the ITU root uses the shared
      # standoc section classes, which are registered here alongside
      # it (the harness dispatch is exact-class, OGC-style).
      class Renderer < Metanorma::Iso::Html::Renderer
        register_render "Metanorma::Itu::Document::Root", :render_document
        register_render "Metanorma::Standoc::Document::Sections::Preface",
                        :render_preface
        register_render "Metanorma::Standoc::Document::Sections::ClauseSection",
                        :render_clause
        register_render "Metanorma::Standoc::Document::Sections::AnnexSection",
                        :render_annex
        register_render "Metanorma::Standoc::Document::Sections::ContentSection",
                        :render_clause
        register_render "Metanorma::Standoc::Document::Sections::TermsSection",
                        :render_terms_section
        register_render "Metanorma::Standoc::Document::Sections::BibliographySection",
                        :render_clause
        register_render "Metanorma::Standoc::Document::Sections::DefinitionSection",
                        :render_clause

        # ITU presentation XML writes its own middle title into <sections>
        # (the "Recommendation ITU-T ..." line, the resolution title with
        # its place, date and title footnotes). Render those paragraphs in
        # place of the ISO title synthesized from bibdata, which carries
        # none of them. Paragraphs without a displayorder are not
        # displayed (isodoc leaves them out), so they do not count.
        def render_doc_title(doc)
          return nil if middle_title_paragraphs?(doc)

          super
        end

        def middle_title_paragraphs?(doc)
          Array(safe_attr(doc.sections, :p)).any? do |p|
            title_paragraph?(p) && safe_attr(p, :displayorder)
          end
        end

        # The ITU doctype vocabulary (recommendation, resolution,
        # recommendation-annex, service-publication, …) is not ISO's: a
        # serialized document may carry the code beside a localized display
        # name, so read the code through the ITU reader.
        def extract_doctype(bibdata)
          Metanorma::Itu::Document::Doctype.code(bibdata)
        end

        # ITU's cover shows the ITU document number and the resolution title
        # lines (types "resolution" and "resolution-placedate") the Relaton
        # ITU item carries.
        def cover_facts(bibdata)
          super.merge(
            "docnumber" => bibdata.docnumber,
            "resolution_title" => title_of_type(bibdata, "resolution"),
            "resolution_placedate" =>
              title_of_type(bibdata, "resolution-placedate"),
          )
        end

        def title_of_type(bibdata, type)
          Array(bibdata&.title).find { |title| title.type == type }&.content
        end
      end
    end
  end
end
