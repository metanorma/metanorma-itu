# frozen_string_literal: true

require_relative "block_renderers"

module Metanorma
  module Itu
    module Docx
      # Column widths that leave room for the longest word of each column,
      # where the table is wide enough: the ISO widths go by the length of
      # the text alone, and break a short heading ("Published") in the word.
      class ColumnWidths < Metanorma::Iso::Docx::Renderers::TableColumnWidths
        # Twips: a generous average for 10 pt bold, and the cell's margins.
        CHARACTER = 115
        MARGINS = 240

        def twips(total)
          widths = super
          return widths if @weights

          least = longest_words.map { |n| (n * CHARACTER) + MARGINS }
          least.sum > total ? widths : widen(widths, least)
        end

        private

        # Each column its least width, and what is left of the table shared
        # in proportion to how much wider the ISO widths made each.
        def widen(widths, least)
          spare = widths.zip(least).map { |width, min| [width - min, 0].max }
          least.zip(share(widths.sum - least.sum, spare)).map(&:sum)
        end

        def share(amount, weights)
          total = [weights.sum, 1].max
          ret = weights.map { |weight| amount * weight / total }
          ret[-1] += amount - ret.sum
          ret
        end

        def longest_words
          ret = Array.new(@cols, 0)
          @table.rows.each do |row|
            words_by_column(row).each do |col, length|
              ret[col] = [ret[col], length].max if col < @cols
            end
          end
          ret
        end

        # Cells that span columns do not count.
        def words_by_column(row)
          col = 0
          Array(row.cells).filter_map do |cell|
            span = [cell.properties&.grid_span&.value.to_i, 1].max
            col += span
            [col - 1, longest_word(cell)] if span == 1
          end
        end

        def longest_word(cell)
          texts(cell).flat_map { |t| t.split(/[\s-]+/) }.map(&:length).max.to_i
        end

        def cell_length(cell)
          texts(cell).map(&:length).max.to_i
        end

        # The text of each paragraph, that of its links included, which
        # Uniword leaves out.
        def texts(cell)
          Array(cell.paragraphs).map do |para|
            links = Array(para.hyperlinks).flat_map { |link| Array(link.runs) }
            [para.text, *links.map(&:text)].join
          end
        end
      end

      # Header rows in bold, repeated on each page; cells aligned as
      # Presentation XML aligns them, and not justified as body text is.
      class TableRenderer < Metanorma::Iso::Docx::Renderers::TableRenderer
        include UncaptionedAnchor

        CELL_HANDLERS = {
          Metanorma::Document::Components::Blocks::NoteBlock =>
            CellNoteHandler,
          Metanorma::Document::Components::AncillaryBlocks::FigureBlock =>
            CellFigureHandler,
        }.freeze
        VERTICAL = { "middle" => "center", "bottom" => "bottom" }.freeze

        private

        def render_table_name(table, doc)
          return super if table.fmt_name || table.name

          anchor_uncaptioned(table, doc)
        end

        def render_table_row(table_row, tbl, row_type, spans)
          super
          row_type == :header or return
          row = tbl.model.rows.last
          row.properties ||= Uniword::Wordprocessingml::TableRowProperties.new
          row.properties.tbl_header =
            Uniword::Wordprocessingml::TableRowProperties
              .coerce_table_header(true)
        end

        def render_cell_content(cell, cell_builder, row_type)
          super
          VERTICAL[cell.valign] and
            cell_builder.vertical_align(VERTICAL[cell.valign])
          default = row_type == :header ? "center" : "left"
          Array(cell_builder.model.paragraphs)
            .each { |p| align(p, cell.align || default) }
        end

        def align(paragraph, value)
          paragraph.properties ||=
            Uniword::Wordprocessingml::ParagraphProperties.new
          paragraph.properties.alignment ||=
            Uniword::Properties::Alignment.new(value: value)
        end

        def ensure_table_grid(table_model, width, weights)
          super
          cols = table_column_count(table_model)
          cols.zero? || weights and return

          widths = ColumnWidths.new(table_model, cols)
            .twips(grid_total(width))
          table_model.grid.columns.zip(widths) { |col, w| col.width = w }
          apply_cell_widths(table_model, widths)
        end

        def cell_registry
          @cell_registry ||= super.tap do |registry|
            CELL_HANDLERS.each do |model, handler|
              registry.register(
                model,
                handler.new(resolver: @resolver,
                            inline_renderer: @inline_renderer,
                            dispatcher: method(:dispatch_cell_element)),
              )
            end
          end
        end
      end
    end
  end
end
