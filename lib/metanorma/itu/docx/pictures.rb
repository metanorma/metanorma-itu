# frozen_string_literal: true

require "uniword"
require "metanorma/image"
require_relative "ooxml"

module Metanorma
  module Itu
    module Docx
      # Sizes of pictures, by the rules of the legacy Word output (Html2Doc):
      # a bare number is pixels, a missing side follows from the picture
      # itself, and a picture larger than the page is scaled down to it. The
      # ISO renderers read a bare number as twips, a fifteenth of that.
      class Pictures
        EMU_PER_PIXEL = 9525
        TWIPS_PER_PIXEL = 15
        # Of the text height, to leave room for the caption.
        HEIGHT_SHARE = 0.9

        # +context+ knows the text width of the section being written.
        def initialize(context, text_height)
          @context = context
          @max_height = (text_height * HEIGHT_SHARE / TWIPS_PER_PIXEL).floor
        end

        # Width and height in EMU of the picture in the file +path+, given
        # its width and height attributes; nils if they cannot be known.
        def size(path, width, height)
          intrinsic = intrinsic_size(path)
          size = parse(width, height, intrinsic)
          return size.to_a.map { |side| side && (side * EMU_PER_PIXEL).round } unless intrinsic

          size = intrinsic if size.empty?
          size.fill(intrinsic, zero_as_missing: true, rounding: :floor)
            .shrink_to_fit(max_width, @max_height, rounding: :floor)
            .to_a.map { |side| side && (side * EMU_PER_PIXEL).round }
        end

        private

        # Intrinsic dimensions as whole pixels, matching the integer
        # dimensions the legacy Word-output sizing read (the raster size
        # reader rounds SVG lengths and reports raster and EMF dimensions
        # as integers).
        def intrinsic_size(path)
          dimensions = Metanorma::Image.dimensions(path)
          return nil unless dimensions&.complete?

          Metanorma::Image::Size.new(dimensions.width.round,
                                     dimensions.height.round)
        end

        def parse(width, height, intrinsic)
          Metanorma::Image::Size.new(
            Metanorma::Image::Size.parse_px(
              width&.to_s, percent_of: intrinsic&.width, rounding: :css,
            ),
            Metanorma::Image::Size.parse_px(
              height&.to_s, percent_of: intrinsic&.height, rounding: :css,
            ),
          )
        end

        def max_width
          (@context.text_width / TWIPS_PER_PIXEL).floor
        end
      end
    end
  end
end
