# frozen_string_literal: true

require "metanorma/iso/html"

module Metanorma
  module Itu
    # HTML format slice for the flavor: the renderer, registered with
    # the harness from itu/document.rb. Renders iso-style; the renderer
    # registers the ITU root (and the shared standoc sections it uses)
    # so the harness dispatch reaches them.
    module Html
      autoload :Cover, "#{__dir__}/html/cover"
      autoload :Renderer, "#{__dir__}/html/renderer"

      # The flavor's theme directory: theme.yaml under themes/itu/.
      THEMES_DIR = File.expand_path("themes", __dir__).freeze
      THEME_DIR = File.join(THEMES_DIR, "itu").freeze

      # The ITU flavor owns its presentation theme: register it so
      # metanorma-document resolves Theme.load(:itu) to this gem's copy
      # (metanorma-document#219: the engine carries no brand themes).
      Metanorma::Html::Theme.register_themes_dir(THEMES_DIR)
    end
  end
end
