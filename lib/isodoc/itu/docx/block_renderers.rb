# frozen_string_literal: true

require "isodoc/iso/docx/adapter"

module IsoDoc
  module Itu
    module Docx
      # The ISO renderers bookmark a table or figure only through its
      # caption, so one without a caption (ITU's history and contribution
      # tables, uncaptioned figures) would lose its id. An empty paragraph
      # ahead of the block carries the id, as the legacy output's anchor
      # did.
      module UncaptionedAnchor
        private

        def anchor_uncaptioned(node, doc)
          anchor = Uniword::Builder::ParagraphBuilder.new
          anchor_paragraph(node, anchor)
          doc << anchor
        end
      end

      # A note in a table cell, bookmarked by its id on its first
      # paragraph; the ISO cell handler writes the note without its id.
      class CellNoteHandler <
        IsoDoc::Iso::Docx::Renderers::TableCellElement::NoteHandler
        def render(element, target)
          @unanchored = element
          super
          @unanchored and anchor_alone(target)
        end

        private

        def render_paragraph(element, target, label: nil)
          anchoring = lambda do |para|
            anchor(para)
            target << para
          end
          super(element, AnchoringTarget.new(anchoring), label: label)
        end

        def anchor_alone(target)
          para = Uniword::Builder::ParagraphBuilder.new
          anchor(para)
          target << para
        end

        def anchor(para)
          @unanchored or return
          IsoDoc::Iso::Docx::Renderers::Anchoring
            .anchor(@inline_renderer.context, @unanchored, para)
          @unanchored = nil
        end

        # Bookmarks the paragraph the ISO handler appends, then appends it.
        AnchoringTarget = Struct.new(:append) do
          def <<(para)
            append.call(para)
          end
        end
      end

      class TableRenderer < IsoDoc::Iso::Docx::Renderers::TableRenderer
        include UncaptionedAnchor

        private

        def render_table_name(table, doc)
          return super if table.fmt_name || table.name

          anchor_uncaptioned(table, doc)
        end

        def cell_registry
          @cell_registry ||= super.tap do |registry|
            registry.register(
              Metanorma::Document::Components::Blocks::NoteBlock,
              CellNoteHandler.new(resolver: @resolver,
                                  inline_renderer: @inline_renderer,
                                  dispatcher: method(:dispatch_cell_element)),
            )
          end
        end
      end

      # Also draws the paragraphs and lists a figure holds in place of an
      # image (ITU pseudocode figures), which the ISO renderer skips, and
      # bookmarks a figure note by the id Presentation XML gives it on the
      # fmt-figure copy (the semantic note keeps only its original-id).
      class FigureRenderer < IsoDoc::Iso::Docx::Renderers::FigureRenderer
        include UncaptionedAnchor

        BODY_BLOCKS = %i[p ol ul].freeze
        NOTE_BLOCKS = %i[ul ol dl table figure formula sourcecode].freeze

        def render(figure, doc)
          figure_name(figure) or anchor_uncaptioned(figure, doc)
          render_body_blocks(figure, doc)
          super
        end

        private

        # In source order: a procedure's paragraphs and lists interleave.
        def render_body_blocks(figure, doc)
          body_blocks(figure).each { |block| @walker.dispatch(block, doc) }
        end

        def body_blocks(figure)
          kinds = BODY_BLOCKS.select { |k| figure.class.attributes.key?(k) }
          if ordered?(figure)
            blocks = []
            each_ordered_element(figure, allow_filter: kinds) do |type, obj|
              blocks << obj if type == :element
            end
            return blocks
          end

          kinds.flat_map { |kind| Array(figure.public_send(kind)) }
        end

        def render_notes(figure, doc)
          return unless figure.class.attributes.key?(:note)

          anchors = formatted_notes(figure)
          Array(figure.note).each_with_index do |note, i|
            render_note(note, note.id ? note : anchors[i] || note, doc)
          end
        end

        # A note holding lists or other blocks goes through the body note
        # renderer, which writes them; a Figurenote paragraph holds only
        # inline text.
        def render_note(note, anchor, doc)
          if rich_note?(note)
            anchor_uncaptioned(anchor, doc)
            @walker.dispatch(note, doc)
          else
            para = build_paragraph(:figure_note)
            @inline_renderer.render(note, para)
            anchor_paragraph(anchor, para)
            doc << para
          end
        end

        def rich_note?(note)
          NOTE_BLOCKS.any? do |kind|
            note.class.attributes.key?(kind) &&
              !Array(note.public_send(kind)).empty?
          end
        end

        def formatted_notes(figure)
          return [] unless figure.class.attributes.key?(:fmt_figure)

          Array(figure.fmt_figure).flat_map { |fmt| Array(fmt.note) }
        end
      end
    end
  end
end
