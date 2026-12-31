# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
  module Itu
    module Docx
      # Every definition list (abbreviations, keys of formulas and figures)
      # is a table of two columns without borders, as in the legacy output.
      class DefinitionListRenderer <
        Metanorma::Iso::Docx::Renderers::DefinitionListRenderer
        # The columns as Presentation XML gives them for every list, which
        # the ISO model does not keep: percentages of the text width.
        COLUMNS = [20, 80].freeze
        DEFAULT_WIDTH = 9639

        def render(definition_list, doc)
          if @context.zone == :formula
            render_formula_key(definition_list, doc)
          else
            render_symbol_table(definition_list, TableTarget.new(self, doc))
          end
          render_attached_notes(definition_list, doc)
        end

        # Sets the columns of the ISO table before it goes to the document.
        TableTarget = Struct.new(:renderer, :doc) do
          def <<(table)
            doc << renderer.lay_out(table)
          end
        end

        def lay_out(table)
          widths = COLUMNS.map { |c| (text_width * c / 100.0).round }
          model = table.model
          fix_width(model.properties, widths.sum)
          model.grid = grid(widths)
          model.rows.each { |row| size_cells(row, widths) }
          table
        end

        private

        def fix_width(properties, width)
          properties.table_width =
            Uniword::Properties::TableWidth.new(w: width, type: "dxa")
          properties.table_layout =
            Uniword::Properties::TableLayout.new(type: "fixed")
        end

        def render_formula_key(definition_list, doc)
          super(definition_list, TableTarget.new(self, doc))
        end

        def formula_key_table
          Uniword::Builder::TableBuilder.new
        end

        def text_width
          @context.text_width || DEFAULT_WIDTH
        end

        def grid(widths)
          Uniword::Wordprocessingml::TableGrid.new(
            columns: widths.map do |w|
              Uniword::Wordprocessingml::GridCol.new(width: w)
            end,
          )
        end

        # The row of a key's footnotes is one cell over both columns.
        def size_cells(row, widths)
          cells = Array(row.cells)
          widths = [widths.sum] if cells.size == 1
          cells.zip(widths).each do |cell, width|
            cell.properties ||= Uniword::Wordprocessingml::TableCellProperties
              .new
            cell.properties.cell_width =
              Uniword::Properties::CellWidth.new(w: width, type: "dxa")
          end
        end

        def resolve_style(style_key)
          super(style_key == :table_body ? :body_text : style_key)
        end
      end
    end
  end
end
