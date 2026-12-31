# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"
require_relative "footnote_renderer"

module Metanorma
  module Itu
    module Docx
      # The ISO small-caps, strikethrough and underline renderers collect
      # only an element's own text, so what it holds beyond plain text is
      # dropped: the words of Z.100's <smallcap><em>agent</em></smallcap>,
      # the references in a struck-through term note. With such content,
      # these renderers write the children in their own formatting, the
      # run property added, as the ISO italic and bold renderers do.
      module RichRunFormat
        def render(element, para)
          return super unless rich_children?(element)

          parent.render_with_run_format(element, para) do |run|
            run.properties.public_send(:"#{run_property}=", run_value)
          end
        end

        private

        def rich_children?(element)
          !element.is_a?(String) && parent.ordered?(element) &&
            parent.has_rich_children?(element)
        end
      end

      class SmallCapRenderer <
        Metanorma::Iso::Docx::InlineRenderers::SmallCapRenderer
        include RichRunFormat

        private

        def run_property = :small_caps
        def run_value = Uniword::Properties::SmallCaps.new(value: true)
      end

      class StrikethroughRenderer <
        Metanorma::Iso::Docx::InlineRenderers::StrikethroughRenderer
        include RichRunFormat

        private

        def run_property = :strike
        def run_value = Uniword::Properties::Strike.new(value: true)
      end

      class UnderlineRenderer <
        Metanorma::Iso::Docx::InlineRenderers::UnderlineRenderer
        include RichRunFormat

        private

        def run_property = :underline
        def run_value = Uniword::Properties::Underline.new(value: "single")
      end

      # An inline picture in the size the legacy Word output gave it.
      class InlineImageRenderer <
        Metanorma::Iso::Docx::InlineRenderers::ImageRenderer
        def render(element, para)
          path = element.source && resolve_path(element.source)
          return super unless path

          width, height =
            parent.pictures.size(path, element.width, element.height)
          para << Uniword::Builder::ImageBuilder
            .create_run(doc, path, width: width, height: height,
                                   alt_text: element.alt)
        rescue ArgumentError
          super
        end
      end

      class InlineRenderer < Metanorma::Iso::Docx::InlineRenderer
        TEXT = Metanorma::Document::Components::TextElements
        RENDERERS = {
          TEXT::SmallCapsElement => SmallCapRenderer,
          Metanorma::Document::Components::Inline::SmallCapElement =>
            SmallCapRenderer,
          TEXT::StrikeElement => StrikethroughRenderer,
          TEXT::UnderlineElement => UnderlineRenderer,
          Metanorma::Document::Components::IdElements::Image =>
            InlineImageRenderer,
          Metanorma::Document::Components::Inline::FnElement =>
            FootnoteRenderer,
        }.freeze

        # The sizes of pictures (Pictures), for the block renderers too.
        attr_reader :pictures

        def initialize(context, resolver, doc, pictures)
          super(context, resolver, doc)
          @pictures = pictures
          RENDERERS.each do |klass, renderer|
            @registry.register(klass, renderer.new(self))
          end
        end
      end
    end
  end
end
