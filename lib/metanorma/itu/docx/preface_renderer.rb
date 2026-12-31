# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"
require_relative "block_renderers"

module Metanorma
  module Itu
    module Docx
      # The sections of the preface the intro page has a box for, by the id
      # of the box, are drawn there (render_box) and left out of the rest.
      #
      # The preface as the legacy ITU Word output drew it: every preface
      # section (summary, keywords, history, foreword, introduction, other
      # clauses) under its title, bookmarked with its id, and the table of
      # contents where the "toc" clause stands. The ISO renderer walks a
      # preface clause's content without its title, and leaves the table of
      # contents to the ISO page flow.
      class PrefaceRenderer < Metanorma::Iso::Docx::PrefaceRenderer
        include UncaptionedAnchor

        CHILDREN = %i[abstract foreword introduction clause].freeze
        CLAUSE_BOXES = { "historybox" => "history", "sourcebox" => "source",
                         "keywordsbox" => "keyword" }.freeze

        # +contents+ draws the table of contents into a document.
        # +sections+ holds, by element name, the preface sections the ISO
        # preface model does not keep (acknowledgements, executive
        # summary), parsed as clauses.
        def initialize(contents:, sections: {}, **)
          super(**)
          @contents = contents
          @sections = sections
          @boxed = []
        end

        def render_box(id, preface, doc)
          section = box_section(id, preface) or return
          @boxed << section
          render_titled_section(section, doc, :preface_clause)
        end

        def render(preface, doc)
          children(preface).each do |child|
            next if @boxed.any? { |section| section.equal?(child) }

            if toc?(child) then @contents.call(doc)
            else render_titled_section(child, doc, :preface_clause)
            end
          end
        end

        private

        def box_section(id, preface)
          return members(preface, :abstract).first if id == "abstractbox"

          type = CLAUSE_BOXES[id] or return
          members(preface, :clause).find { |clause| clause.type == type }
        end

        # An untitled section (ITU's editors table) keeps its id on an
        # empty paragraph, as the ISO renderer bookmarks only the title.
        def render_titled_section(section, doc, style_key)
          section.fmt_title || section.title or anchor_uncaptioned(section, doc)
          super
        end

        # The preface sections in source order.
        def children(preface)
          queues = CHILDREN.to_h { |attr| [attr, members(preface, attr)] }
            .merge(@sections.transform_values(&:dup))
          ordered = element_names(preface).filter_map { |n| queues[n]&.shift }
          ordered + queues.values.flatten
        end

        def element_names(preface)
          Array(preface.element_order).select { |el| element?(el) }
            .map { |el| el.name.to_sym }
        end

        def members(preface, attr)
          return [] unless preface.class.attributes.key?(attr)

          Array(preface.public_send(attr)).compact
        end

        def element?(node)
          node.respond_to?(:element?) && node.element?
        end

        def toc?(child)
          child.class.attributes.key?(:type) && child.type == "toc"
        end
      end
    end
  end
end
