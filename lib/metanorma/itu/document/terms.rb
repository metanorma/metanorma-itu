# frozen_string_literal: true

module Metanorma
  module Itu
    module Document
      # The ITU term vocabulary over the Standoc terms model.
      module Terms
        # An ITU term definition may include a table among its verbal
        # definition blocks (e.g. the table of elements a Recommendation's
        # clauses follow), which the Standoc verbal definition model does not
        # carry.
        class VerbalExpression < ::Metanorma::Standoc::Document::Terms::VerbalExpression
          attribute :table,
                    ::Metanorma::Document::Components::Tables::TableBlock,
                    collection: true

          xml do
            element "verbal-definition"
            ordered
            map_element "table", to: :table
          end
        end
      end
    end
  end
end
