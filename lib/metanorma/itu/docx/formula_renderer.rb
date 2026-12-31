# frozen_string_literal: true

require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"

module Metanorma
  module Itu
    module Docx
      # A numbered equation stands at the centre tab stop of the Formula
      # style and its number at the right one, after a tab each. Word sets
      # a display equation (m:oMathPara) that shares its paragraph with
      # other text as an inline one, so the equation is written as such.
      class FormulaRenderer < Metanorma::Iso::Docx::FormulaRenderer
        # The style's stops: left, centre (the equation), right.
        TABS_BEFORE = 2

        private

        def append_formula_name(formula, builder)
          name = formula_name_text(formula)
          return if name.nil? || name.empty?

          equations = take_display_equations(builder.model)
          TABS_BEFORE.times { builder << tab }
          equations.each { |equation| builder << equation }
          super
        end

        def take_display_equations(para)
          equations = para.o_math_paras.flat_map { |math| Array(math.o_math) }
          para.o_math_paras.clear
          para.element_order&.reject! { |el| el.name == "oMathPara" }
          equations
        end

        def tab
          Uniword::Wordprocessingml::Run
            .new(tab: Uniword::Wordprocessingml::Tab.new)
        end
      end
    end
  end
end
