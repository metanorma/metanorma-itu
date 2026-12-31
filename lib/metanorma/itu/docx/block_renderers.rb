# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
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

      # A picture in the size the legacy Word output gave it, centred, and
      # on one page with the caption that follows.
      class ImageRenderer < Metanorma::Iso::Docx::Renderers::ImageRenderer
        private

        def resolved_image_dimensions(path, width, height)
          @inline_renderer.pictures.size(path, width, height)
        end

        def image_paragraph_style(_width)
          :figure_image
        end

        def build_paragraph(*)
          super.tap do |para|
            para.align = "center"
            para.keep_next if @context.in_figure
          end
        end
      end

      # A note in a table cell, bookmarked by its id on its first
      # paragraph; the ISO cell handler writes the note without its id.
      class CellNoteHandler <
        Metanorma::Iso::Docx::Renderers::TableCellElement::NoteHandler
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
          Metanorma::Iso::Docx::Renderers::Anchoring
            .anchor(@inline_renderer.context, @unanchored, para)
          @unanchored = nil
        end

        # A figure in the note: ITU's figure renderer for ISO's.
        def rich_blocks
          @rich_blocks ||= super.tap do |registry|
            registry.register(
              Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
              FigureRenderer.in_cell(
                resolver: @resolver, inline_renderer: @inline_renderer,
                walker: Metanorma::Iso::Docx::Renderers::Walker
                  .new(method(:dispatch_block))
              ),
            )
          end
        end

        # Bookmarks the paragraph the ISO handler appends, then appends it.
        AnchoringTarget = Struct.new(:append) do
          def <<(para)
            append.call(para)
          end
        end
      end

      # A figure in a table cell, drawn as ITU draws one in the body.
      class CellFigureHandler <
        Metanorma::Iso::Docx::Renderers::TableCellElement::FigureHandler
        private

        def renderer
          @renderer ||= FigureRenderer.in_cell(
            resolver: @resolver, inline_renderer: @inline_renderer,
            walker: Metanorma::Iso::Docx::Renderers::Walker.new(@dispatcher)
          )
        end
      end

      # "NOTE - " with a space after it, not ISO's tab.
      class NoteRenderer < Metanorma::Iso::Docx::Renderers::NoteRenderer
        private

        def append_label(para, text, inline: false, spaced: false)
          text &&= text.sub(/[[:space:]]+\z/, "")
          super(para, text, inline: inline, spaced: spaced || inline)
        end
      end

      # The title of an example is a line of its own.
      class ExampleRenderer < Metanorma::Iso::Docx::Renderers::ExampleRenderer
        def render(example, doc)
          @context.with_example do
            title(example, doc)
            block_children(example).each { |c| @walker.dispatch(c, doc) }
          end
        end

        private

        def title(example, doc)
          name = attribute_value(example, :fmt_name)
          return unless name

          para = build_paragraph(:example_title)
          @inline_renderer.render(name, para)
          anchor_paragraph(example, para)
          para.keep_next
          doc << para
        end
      end

      # Also draws the paragraphs and lists a figure holds in place of an
      # image (ITU pseudocode figures), which the ISO renderer skips, and
      # bookmarks a figure note by the id Presentation XML gives it on the
      # fmt-figure copy (the semantic note keeps only its original-id).
      class FigureRenderer < Metanorma::Iso::Docx::Renderers::FigureRenderer
        include UncaptionedAnchor

        BODY_BLOCKS = %i[p ol ul].freeze
        NOTE_BLOCKS = %i[ul ol dl table figure formula sourcecode].freeze

        # A renderer for the figures of a table cell, whose blocks +walker+
        # takes back to the cell.
        def self.in_cell(resolver:, inline_renderer:, walker:)
          options = { resolver: resolver, inline_renderer: inline_renderer,
                      context: inline_renderer.context, walker: walker }
          new(**options, image_renderer: ImageRenderer.new(**options))
        end

        def render(figure, doc)
          return render_parts(figure, doc) { super } if figure_name(figure)

          anchoring = Metanorma::Iso::Docx::Renderers::Anchoring
          first = anchoring.first_paragraph_added(doc) do
            render_parts(figure, doc) { super }
          end
          if first then anchor_paragraph(figure, first)
          else anchor_uncaptioned(figure, doc)
          end
        end

        private

        def render_parts(figure, doc)
          render_body_blocks(figure, doc)
          yield
        end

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
