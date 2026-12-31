# frozen_string_literal: true

require "delegate"
require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
  module Itu
    module Docx
      # A second reference to a footnote points back to the first with a
      # NOTEREF field, as in the legacy output. Word numbers every
      # w:footnoteReference anew, one that repeats an id included.
      class FootnoteRenderer <
        Metanorma::Iso::Docx::InlineRenderers::FootnoteRenderer
        W = Uniword::Wordprocessingml

        # The paragraph; bookmarks the footnote references added to it.
        class Target < SimpleDelegator
          def initialize(para, context)
            super(para)
            @context = context
          end

          def <<(element)
            note = element.footnote_reference if element.is_a?(W::Run)
            note ? bookmark(note.id, element) : super
            self
          end

          private

          def bookmark(note_id, run)
            id = @context.next_bookmark_id.to_s
            name = FootnoteRenderer.bookmark_name(note_id)
            [W::BookmarkStart.new(id: id, name: name), run,
             W::BookmarkEnd.new(id: id)].each { |e| __getobj__ << e }
          end
        end

        def self.bookmark_name(note_id)
          "_RefFootnote#{note_id}"
        end

        def render(element, para)
          para = Target.new(para, context) unless parent.in_footnote_body?
          super
        end

        private

        def append_cached_reference(para, cache_key)
          id = parent.cached_footnote_id(cache_key)
          name = FootnoteRenderer.bookmark_name(id)
          instruction = W::InstrText.new(text: "NOTEREF #{name} \\h")
          [field("begin"), W::Run.new(instr_text: instruction),
           field("separate"), W::Run.new(text: id.to_s), field("end")]
            .each do |run|
              parent.apply_run_char_style(run, :footnote_reference)
              para << run
            end
        end

        def field(type)
          W::Run.new(field_char: W::FieldChar.new(fldCharType: type))
        end
      end
    end
  end
end
