# frozen_string_literal: true

require "uniword"
require "vectory"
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

        # What Vectory reads of an img element.
        Attributes = Struct.new(:name, :width, :height)

        # +context+ knows the text width of the section being written.
        def initialize(context, text_height)
          @context = context
          @max_height = text_height * HEIGHT_SHARE / TWIPS_PER_PIXEL
        end

        # Width and height in EMU of the picture in the file +path+, given
        # its width and height attributes; nils if they cannot be known.
        def size(path, width, height)
          image = Attributes.new("img", width&.to_s, height&.to_s)
          Vectory.image_resize(image, path, @max_height.floor, max_width)
            .map { |side| side && (side * EMU_PER_PIXEL).round }
        end

        private

        def max_width
          (@context.text_width / TWIPS_PER_PIXEL).floor
        end
      end
    end
  end
end
