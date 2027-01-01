# frozen_string_literal: true

require "liquid"
require "metanorma/standoc"

module Metanorma
  module Itu
    module Document
      # The bibliographic abstract the ITU make_abstract copies preserves the
      # abstract's page break and display text, which Relaton's block
      # allowlist omits.
      class AbstractWithPagebreak < ::Metanorma::Document::Relaton::Abstract
      end

      # The ITU document builder over the Standoc document vocabulary: the
      # ITU bibliographic record (Relaton ITU), the ITU boilerplate, and the
      # ITU source conventions — the abstract copied into the bibliography,
      # preface clauses, appendix annexes, references, typed clauses (scope,
      # conventions), the ITU terms and definitions model, and the ITU
      # extension sections the recommendation doctype always carries.
      class Builder < ::Metanorma::Document::Builder
        S = ::Metanorma::Standoc::Document::Sections
        T = ::Metanorma::Standoc::Document::Terms
        C = ::Metanorma::Document::Components
        CORE = ::Ceradoc::CoreModel

        autoload :Bibdata, "#{__dir__}/builder/bibdata"

        # The section-type titles Standoc streamlines to a canonical type.
        SECTIONTYPE_STREAMLINE = {
          "terms and definitions" => [
            "terms, definitions, symbols and abbreviated terms",
            "terms, definitions, symbols and abbreviations",
            "terms, definitions and symbols",
            "terms, definitions and abbreviations",
            "terms, definitions and abbreviated terms",
            "terms and definitions",
          ],
          "symbols and abbreviated terms" => [
            "symbols and abbreviated terms", "symbols", "abbreviated terms",
            "abbreviations", "symbols and abbreviations"
          ],
          "acknowledgements" => %w[acknowledgements acknowledgments],
          "executivesummary" => %w[
            executive\ summary executive-summary executive_summary
          ],
          "metanorma-extension" => %w[misc-container metanorma-extension],
        }.freeze

        # The ITU streamline of section titles onto the Standoc section
        # types (Metanorma::Itu::Converter#sectiontype_streamline).
        ITU_STREAMLINE = {
          "definitions" => "terms and definitions",
          "terms defined elsewhere" => "terms and definitions",
          "terms defined in this recommendation" => "terms and definitions",
          "abbreviations and acronyms" => "symbols and abbreviated terms",
          "references" => "normative references",
        }.freeze

        PREFACE_CLAUSE_NAMES = %w[
          abstract foreword introduction metanorma-extension termdocsource
          acknowledgements executivesummary
        ].freeze

        MAIN_CLAUSE_NAMES = [
          "normative references", "terms and definitions", "scope",
          "symbols and abbreviated terms", "clause", "bibliography"
        ].freeze

        TERM_CLAUSE_NAMES = %w[
          terms defined elsewhere
          terms defined in this recommendation
        ].freeze

        # ---- document body -------------------------------------------------

        def build_body(root, body)
          initialize_section_state
          @preface_items = { clauses: [] }
          @bibitems = {}
          prefetch_bibliography(body)
          blocks = Array(body).reject do |node|
            comment?(node) || document_title?(node)
          end
          leading, nodes = split_leading(blocks)
          add_preamble_foreword(root, leading) unless leading.empty?
          nodes.each_with_index do |node, index|
            add_top_node(root, node, "document/#{index}")
          end
          add_preface(root)
          insert_missing_sections(root) if insert_missing_sections?
          insert_empty_clauses(root)
          root
        end

        private

        # ITU header_rows_cleanup: every header cell in a table head is
        # centred.
        def table(node, path)
          result = super
          Array(result.thead&.tr).each do |row|
            Array(row.th).each { |cell| cell.align = "center" }
          end
          result
        end

        def initialize_section_state
          @preface = true
          @sectiontype_seen = []
          @sectiontype_seen_canonical = []
        end

        def bibliography_data(document)
          raise ArgumentError,
                "The ITU document model needs the flavor converter" unless @converter

          Bibdata.build(@node, converter: @converter, document: document)
        end

        def add_top_node(root, node, path)
          if node.is_a?(CORE::Bibliography)
            add_bibliography(root, node, path)
          elsif node.is_a?(CORE::SectionElement) ||
              node.is_a?(CORE::HeaderElement)
            add_top_section(root, node, path)
          else
            add_loose_block(root, node, path)
          end
        end

        # The blocks before the first section are the ITU foreword.
        def split_leading(blocks)
          index = blocks.index do |node|
            node.is_a?(CORE::SectionElement) ||
              node.is_a?(CORE::HeaderElement) ||
              node.is_a?(CORE::Bibliography)
          end
          return [blocks, []] if index.nil?
          return [[], blocks] if index.zero?

          [blocks[0...index], blocks[index..]]
        end

        def add_preamble_foreword(root, nodes)
          foreword = S::Foreword.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "informative",
          )
          label = document_label("foreword", document_language) || "Foreword"
          foreword.title = title_element(label)
          Array(nodes).each_with_index do |node, index|
            block(foreword, node, "document/foreword/#{index}")
          end
          root.preface ||= S::Preface.new
          append(root.preface, "foreword", foreword)
        end

        def add_loose_block(root, node, path)
          root.sections.clause ||= []
          clause = S::ClauseSection.new(id: "_#{Metanorma::Utils.random_uuid}")
          clause.obligation = "normative"
          clause.inline_header = false
          block(clause, node, "#{path}/block")
          append(root.sections, "clause", clause)
        end

        # ---- top-level section classification ------------------------------

        def add_top_section(root, node, path)
          style = section_style(node)
          type = sectiontype(node)
          return if %w[metanorma-extension index].include?(type) ||
            style == "index"

          if style == "abstract"
            @preface_items[:abstract] = [node, path]
          else
            add_typed_top_section(root, node, path, type, style)
          end
        end

        def add_typed_top_section(root, node, path, type, style)
          case type
          when "introduction"
            @preface_items[:introduction] = [node, path]
          when "foreword"
            @preface_items[:foreword] = [node, path]
          when "acknowledgements"
            @preface_items[:acknowledgements] = [node, path]
          when "executivesummary"
            @preface_items[:executivesummary] = [node, path]
          when "scope"
            append(root.sections, "clause",
                   build_clause(node, path, type: "scope"))
          when "conventions"
            append(root.sections, "clause",
                   build_clause(node, path, type: "conventions"))
          when "normative references"
            add_references(root, node, path, normative: true)
          when "terms and definitions"
            append(root.sections, "clause", build_terms_clause(node, path))
          when "symbols and abbreviated terms"
            append(root.sections, "definitions",
                   build_definitions_section(node, path))
          when "bibliography"
            add_references(root, node, path, normative: false)
          else
            add_untitled_top_section(root, node, path, style)
          end
        end

        def add_untitled_top_section(root, node, path, style)
          if style == "appendix" && node.level.to_i == 1
            append(root, "annex", build_annex(node, path))
          elsif style == "preface"
            @preface_items[:clauses] << [node, path]
          else
            append(root.sections, "clause", build_clause(node, path))
          end
        end

        # ---- section typing (the ITU sectiontype state machine) -----------

        def sectiontype(node, level = true)
          ret = sectiontype_standoc(node, level)
          return nil if ret.nil?

          heading = sectiontype_streamline(section_attr(node, "heading")&.downcase)
          if ret == "terms and definitions" &&
              heading != "terms and definitions" && node.level.to_i > 1
            return nil
          end
          if ret == "symbols and abbreviated terms" &&
              heading != "symbols and abbreviated terms" && node.level.to_i > 1
            return nil
          end

          ret
        end

        def sectiontype_standoc(node, level)
          ret = sectiontype1(node)
          ret1 = preface_main_filter(sectiontype_streamline(ret), node)
          return ret1 if %w[symbols and abbreviated terms
                            metanorma-extension].include?(ret1)
          return nil unless !level || node.level.to_i <= 1 ||
            section_attr(node, "heading")
          return nil if section_attr(node, "heading").nil? &&
            @sectiontype_seen.include?(ret)

          @sectiontype_seen << ret unless ret1.nil?
          @sectiontype_seen_canonical << ret1 unless ret1.nil?
          ret1
        end

        def sectiontype1(node)
          return "abstract" if section_style(node) == "abstract"

          heading = section_attr(node, "heading")
          return heading.to_s.downcase unless heading.nil? || heading.empty?

          normalized_title(section_title(node))
        end

        def sectiontype_streamline(ret)
          value = ret.to_s
          return ITU_STREAMLINE[value] if ITU_STREAMLINE.key?(value)

          SECTIONTYPE_STREAMLINE.each do |type, titles|
            return type if titles.include?(value)
          end
          value
        end

        def preface_main_filter(ret, node)
          return ret if node.level.to_i > 1

          start_main_section(ret, node)
          return nil if @preface && MAIN_CLAUSE_NAMES.include?(ret)
          return nil if !@preface && PREFACE_CLAUSE_NAMES.include?(ret)

          ret
        end

        def start_main_section(ret, node)
          return if section_style(node) == "preface"

          @preface = false if MAIN_CLAUSE_NAMES.include?(ret)
          if (PREFACE_CLAUSE_NAMES &
              (@sectiontype_seen_canonical + [ret])).empty?
            @preface = false
          end
        end

        # ---- preface -------------------------------------------------------

        def add_preface(root)
          items = @preface_items
          if (node, path = items[:abstract])
            root.preface ||= S::Preface.new
            abstract = build_content_section(node, path, S::Abstract)
            append(root.preface, "abstract", abstract)
            attach_bibdata_abstract(root, abstract)
          end
          if (node, path = items[:foreword])
            root.preface ||= S::Preface.new
            append(root.preface, "foreword",
                   build_content_section(node, path, S::Foreword,
                                         obligation: "informative"))
          end
          if (node, path = items[:introduction])
            root.preface ||= S::Preface.new
            label = document_label("introduction", document_language) ||
              "Introduction"
            append(root.preface, "introduction",
                   build_content_section(node, path, S::Introduction,
                                         obligation: "informative",
                                         title_text: label))
          end
          items[:clauses].each do |node, path|
            root.preface ||= S::Preface.new
            append(root.preface, "clause",
                   build_clause(node, path, obligation: "informative",
                                              type: preface_clause_type(node)))
          end
          if (node, path = items[:acknowledgements])
            root.preface ||= S::Preface.new
            append(root.preface, "acknowledgements",
                   build_content_section(node, path, S::Acknowledgements,
                                         obligation: "informative"))
          end
          if (node, path = items[:executivesummary])
            root.preface ||= S::Preface.new
            label = document_label("executivesummary", document_language) ||
              "Executive summary"
            append(root.preface, "executivesummary",
                   build_content_section(node, path, S::ContentSection,
                                         obligation: "informative",
                                         title_text: label))
          end
        end

        # ITU clause_parse: a `source` or `history` preface clause carries
        # its section type.
        def preface_clause_type(node)
          value = normalized_title(sectiontype1(node))
          %w[source history].include?(value) ? value : nil
        end

        def build_content_section(node, path, klass, obligation: nil,
                                  title_text: nil)
          section = klass.new(id: "_#{Metanorma::Utils.random_uuid}")
          section.obligation = obligation if obligation
          anchor = authored_anchor(node)
          section.anchor = anchor if anchor
          title = title_element(title_text || section_title(node), node, path)
          section.title = title if title
          add_section_children(section, node, path, obligation: obligation)
          section
        end

        # The bibliography abstract: the abstract section's content without
        # ids, copied into the bibliographic record (the ITU cleanup's
        # make_abstract).
        def attach_bibdata_abstract(root, abstract)
          blocks = abstract_ordered_blocks(abstract)
          if abstract.respond_to?(:pagebreak)
            Array(abstract.pagebreak).each do |pagebreak|
              blocks << pagebreak unless blocks.any? do |block|
                block.equal?(pagebreak)
              end
            end
          end
          blocks = Array(abstract.paragraphs) if blocks.empty?
          return if blocks.empty? || !root.bibdata

          content = blocks.map do |block|
            block.to_xml(declaration: false)
          end.join("\n").gsub(/ id="[^"]*"/, "")
          root.bibdata.abstract = [
            AbstractWithPagebreak.new(content: content),
          ]
        end

        # The abstract's block children in document order (paragraphs,
        # lists, tables, ...), excluding the section title.
        def abstract_ordered_blocks(abstract)
          rules = abstract.class.mappings_for(:xml).elements.select(&:to)
          by_name = rules.to_h { |rule| [rule.name.to_s, rule] }
          counts = Hash.new(0)
          Array(abstract.element_order).filter_map do |entry|
            next unless entry.respond_to?(:element?) && entry.element?

            rule = by_name[entry.name.to_s] or next
            definition = abstract.class.attributes[rule.to]
            value = abstract.public_send(rule.to)
            if definition&.collection?
              value = Array(value)[counts[rule]]
              counts[rule] += 1
            else
              next if counts[rule].positive?

              counts[rule] += 1
            end
            value
          end
        end

        # ---- clauses, annexes, sections ------------------------------------

        def build_clause(node, path, type: nil, obligation: nil, klass: nil,
                         title_text: nil)
          clause = (klass || S::ClauseSection).new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          clause.obligation = obligation || section_obligation(node)
          anchor = authored_anchor(node)
          clause.anchor = anchor if anchor
          title = title_element(title_text || section_title(node), node, path)
          clause.title = title if title
          clause.type = type if type && !type.empty?
          clause.inline_header = inline_header?(node, title)
          clause.unnumbered = true if unnumbered_section?(node)
          add_section_children(clause, node, path,
                               obligation: clause.obligation)
          clause
        end

        def build_annex(node, path)
          annex = S::AnnexSection.new(id: "_#{Metanorma::Utils.random_uuid}")
          anchor = authored_anchor(node)
          annex.anchor = anchor if anchor
          annex.obligation = section_obligation(node)
          annex.inline_header = inline_header?(node, title_element(
            section_title(node), node, path
          ))
          annex.unnumbered = true if unnumbered_section?(node)
          title = title_element(section_title(node), node, path)
          annex.title = title if title
          add_section_children(annex, node, path, obligation: annex.obligation)
          annex
        end

        def add_section_children(parent, node, path, obligation: "normative")
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if child.is_a?(CORE::Bibliography)
              normative = bibliography_normative?(child)
              if parent.class.attributes.key?(:references)
                append(parent, "references",
                       references_section(child, at, normative: normative))
              else
                add_references(@root, child, at, normative: normative)
              end
            elsif child.is_a?(CORE::SectionElement)
              append_child_section(parent, child, at, obligation)
            elsif child.is_a?(CORE::HeaderElement) && child.document_title?
              next
            else
              block(parent, child, at)
            end
          end
        end

        def append_child_section(parent, node, path, obligation)
          style = section_style(node)
          if style == "appendix"
            append(parent, "clause", build_annex_clause(node, path, obligation))
          else
            append(parent, "clause",
                   build_clause(node, path,
                                type: nested_clause_type(node),
                                obligation: section_obligation(
                                  node, default: obligation
                                )))
          end
        end

        # An appendix inside a clause is a clause in the legacy export.
        def build_annex_clause(node, path, obligation)
          build_clause(node, path,
                       obligation: section_obligation(node,
                                                      default: obligation))
        end

        def nested_clause_type(node)
          value = section_attr(node, "type")
          return value unless value.nil? || value.empty?

          title = normalized_title(sectiontype1(node))
          return "conventions" if title == "conventions"

          nil
        end

        def inline_header?(node, title)
          explicit = section_attr(node, "inline-header")
          unless explicit.nil?
            return !%w[false no 0].include?(explicit.to_s.strip.downcase)
          end
          return true if inline_header_option?(node)
          return false if title
          return false unless resolution?

          node.level.to_i > 1
        end

        def inline_header_option?(node)
          options = section_attr(node, "options").to_s.split(/[ ,]/)
          return true if options.include?("inline-header")

          section_style(node).to_s.split("%").include?("inline-header")
        end

        def unnumbered_section?(node)
          return true if section_attr(node, "unnumbered") == "true"

          options = section_attr(node, "options").to_s.split(/[ ,]/)
          return true if options.include?("unnumbered")

          section_style(node).to_s.start_with?("%unnumbered")
        end

        def resolution?
          @node&.attr("doctype").to_s.strip.gsub(/\s+/, "-").downcase ==
            "resolution"
        end

        # ---- terms and definitions -----------------------------------------

        def build_terms_clause(node, path)
          clause = S::ClauseSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            type: "terms",
            obligation: section_obligation(node),
          )
          anchor = authored_anchor(node)
          clause.anchor = anchor if anchor
          title = title_element(section_title(node), node, path)
          clause.title = title if title
          clause.unnumbered = true if unnumbered_section?(node)
          add_clause_terms_boilerplate(clause, node)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if child.is_a?(CORE::SectionElement)
              add_terms_child(clause, child, at)
            elsif child.is_a?(CORE::Bibliography)
              add_bibliography(@root, child, at)
            else
              block(clause, child, at)
            end
          end
          clause
        end

        # The ITU term_defs_boilerplate: inserted after the terms clause's
        # title when the clause holds direct term/terms entries and no
        # internal/external terms subclause.
        def add_clause_terms_boilerplate(clause, node)
          children = Array(node.children).reject { |child| comment?(child) }
          first = children.first
          return unless first.is_a?(CORE::SectionElement)
          return if children.grep(CORE::SectionElement).any? do |child|
            typed_terms_child?(child)
          end

          add_label_paragraph(clause, "term_def_boilerplate", "terms")
        end

        def typed_terms_child?(node)
          title = normalized_title(sectiontype1(node))
          title == "terms defined elsewhere" ||
            title == "terms defined in this recommendation"
        end

        def add_terms_child(clause, node, path)
          title = normalized_title(sectiontype1(node))
          if title == "terms defined elsewhere"
            append(clause, "terms",
                   build_terms_section(node, path, type: "external"))
          elsif title == "terms defined in this recommendation"
            append(clause, "terms",
                   build_terms_section(node, path, type: "internal"))
          elsif symbols_title?(node)
            append(clause, "definitions",
                   build_definitions_section(node, path))
          elsif has_child_sections?(node)
            append(clause, "terms", build_terms_section(node, path))
          elsif sectiontype_streamline(title) == "terms and definitions"
            append(clause, "clause",
                   build_clause(node, path,
                                obligation: clause.obligation))
          else
            append(clause, "term", build_term(node, path))
          end
        end

        def has_child_sections?(node)
          Array(node.children).any? { |child| child.is_a?(CORE::SectionElement) }
        end

        def symbols_title?(node)
          sectiontype_streamline(normalized_title(sectiontype1(node))) ==
            "symbols and abbreviated terms"
        end

        def build_terms_section(node, path, type: nil)
          terms = S::TermsSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node),
          )
          terms.type = type if type
          anchor = authored_anchor(node)
          terms.anchor = anchor if anchor
          title = title_element(terms_title(node, type), node, path)
          terms.title = title if title
          add_terms_section_boilerplate(terms, node, type)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if child.is_a?(CORE::SectionElement)
              if has_child_sections?(child)
                append(terms, "terms", build_terms_section(child, at))
              else
                append(terms, "term", build_term(child, at))
              end
            else
              block(terms, child, at)
            end
          end
          terms
        end

        # The ITU section_names_terms_cleanup titles the typed terms
        # sections with the ITU labels.
        def terms_title(node, type)
          return section_title(node) if type.nil?

          label = document_label("#{type}_termsdef", document_language)
          return label if label && !label.empty?

          section_title(node)
        end

        def build_definitions_section(node, path)
          definitions = S::DefinitionSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node),
          )
          anchor = authored_anchor(node)
          definitions.anchor = anchor if anchor
          definitions.title = title_element(section_title(node), node, path)
          previous = @in_definitions
          @in_definitions = true
          add_definitions_boilerplate(definitions, node)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            block(definitions, child, "#{path}/children/#{index}")
          end
          definitions
        ensure
          @in_definitions = previous
        end

        def add_terms_section_boilerplate(terms, node, type)
          first = Array(node.children).find { |child| !comment?(child) }
          return if first.is_a?(CORE::ParagraphBlock)

          label_key = case type
                      when "external" then "external_terms_boilerplate"
                      when "internal"
                        has_child_sections?(node) ?
                          "internal_terms_boilerplate" : "no_terms_boilerplate"
                      end
          return if label_key.nil?

          add_label_paragraph(terms, label_key, "terms")
        end

        def add_definitions_boilerplate(definitions, node)
          first = Array(node.children).find { |child| !comment?(child) }
          return if first.is_a?(CORE::ParagraphBlock)

          add_label_paragraph(definitions, "symbols_boilerplate",
                              "definitions")
        end

        def add_label_paragraph(parent, key, path)
          label = document_label(key, document_language)
          return if label.nil? || label.empty?

          append(parent, "p",
                 paragraph(CORE::ParagraphBlock.new(content: label),
                           "document/#{path}/boilerplate"))
        end

        # ---- term entries ---------------------------------------------------

        def build_term(node, path)
          name = section_title(node)
          anchor = authored_anchor(node) || unique_anchor("term", name)
          term = T::Term.new(id: "_#{Metanorma::Utils.random_uuid}",
                             anchor: anchor)
          register_term_designation(name, anchor, designation: name)
          add_term_body(term, node, path, name)
          term
        end

        def preferred_designation(name)
          T::Designation.new(
            expression: T::TermExpression.new(
              name: [T::TermNameElement.new(text: [name.to_s])],
            ),
          )
        end

        def add_term_body(term, node, path, name)
          direct = []
          definitions = []
          notes = []
          sources = []
          flush = lambda do
            next if direct.empty?

            definitions << T::TermDefinition.new(
              id: "_#{Metanorma::Utils.random_uuid}",
              verbalexpression: direct_verbal_expression(direct, path),
            )
            direct = []
          end
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if term_source_block?(child)
              flush.call
              source = build_term_source(child, at)
              sources << source if source
            elsif term_note_block?(child)
              flush.call
              notes << build_term_note(child, at)
            else
              direct << child
            end
          end
          flush.call
          term.preferred = [preferred_designation(name)]
          term.definition = definitions unless definitions.empty?
          term.note = notes unless notes.empty?
          unless sources.empty?
            # The legacy term_termsource_to_designation cleanup moves a
            # term's source into the preceding designator when no other
            # element sits between them (an external term with only its
            # designation: the source belongs to the preferred designation).
            if definitions.empty? && notes.empty?
              term.preferred.first.sources = sources
            else
              term.source = sources
            end
          end
        end

        # The direct blocks of a term entry: the legacy
        # generate_termdefinitions wraps them all in one definition.
        def direct_verbal_expression(blocks, path)
          verbal = Terms::VerbalExpression.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          blocks.each_with_index do |child, index|
            block(verbal, child, "#{path}/definition/#{index}")
          end
          verbal
        end

        def term_source_block?(node)
          return false unless node.is_a?(CORE::ParagraphBlock)
          return true if section_attr(node, "role").to_s == "source"

          children = Array(node.children).reject do |child|
            child.is_a?(CORE::TextContent) && child.text.to_s.strip.empty?
          end
          children.first.is_a?(CORE::CrossReferenceElement)
        end

        def build_term_source(node, path)
          children = Array(node.children).reject do |child|
            child.is_a?(CORE::TextContent) && child.text.to_s.strip.empty?
          end
          first = children.first
          return nil unless first.is_a?(CORE::CrossReferenceElement)

          target = first.target.to_s
          origin = ::Metanorma::Document::Components::ReferenceElements::Citation.new(
            bibitemid: target, type: "inline", citeas: bibitem_citeas(target),
          )
          localities = term_source_localities(first)
          origin.locality_stack = localities unless localities.empty?
          source = T::TermSource.new(
            status: term_source_status(children),
            type: "authoritative",
            origin: origin,
          )
          modification = term_source_modification(children, path)
          source.modification = modification if modification
          source
        end

        def term_source_localities(first)
          args = Array(first.reference_args)
          stack = ::Metanorma::Document::Relaton::LocalityStack.new
          args.each do |arg|
            locality = ::Metanorma::Document::Relaton::BibItemLocality.new(
              type: arg.name.to_s,
            )
            locality.reference_from = arg.value.to_s
            stack.locality << locality
          end
          args.empty? ? [] : [stack]
        end

        def term_source_status(children)
          term_source_modification_text(children).empty? ? "identical" : "modified"
        end

        def term_source_modification(children, path)
          text = term_source_modification_text(children)
          return nil if text.empty?

          modification = ::Metanorma::Document::Components::ReferenceElements::SourceModification.new
          modification.p = [paragraph(CORE::ParagraphBlock.new(content: text),
                                      "#{path}/modification", authored: false)]
          modification
        end

        def term_source_modification_text(children)
          text = Array(children[1..]).grep(CORE::TextContent).map(&:text)
            .join.strip
          text.start_with?(",") ? text.delete_prefix(",").strip : text
        end

        def term_note_block?(node)
          node.is_a?(CORE::AnnotationBlock) &&
            node.annotation_type.to_s.casecmp("note").zero?
        end

        def build_term_note(node, path)
          note = T::TermNote.new(id: id(node, path))
          Array(node.children).each_with_index do |child, index|
            block(note, child, "#{path}/#{index}")
          end
          note
        end

        # ---- bibliography ---------------------------------------------------

        def reference_resolver
          @reference_resolver ||=
            ::Metanorma::Document::Builder::Bibliography.new(@converter, @node)
        end

        def add_bibliography(root, node, path)
          add_references(root, node, path, normative: bibliography_normative?(node))
        end

        def bibliography_normative?(node)
          title = node.respond_to?(:title) ? section_title(node) : ""
          heading = node.respond_to?(:attributes) ?
            section_attr(node, "heading") : nil
          text = heading.nil? || heading.empty? ? title : heading
          sectiontype_streamline(normalized_title(text)) ==
            "normative references"
        end

        def add_references(root, node, path, normative:)
          section = references_section(node, path, normative: normative)
          root.bibliography ||= S::BibliographySection.new
          append(root.bibliography, "references", section)
        end

        def references_section(node, path, normative:)
          section = S::StandardReferencesSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            normative: normative,
            obligation: "informative",
          )
          anchor = node.respond_to?(:id) && authored_anchor(node)
          section.anchor = anchor if anchor
          section.title = references_title(node, normative)
          section.references = references_entries(node).each_with_index.map do |entry, index|
            track_refid(entry.anchor_name)
            bibliography_item(entry, "#{path}/#{index}")
          end
          references_children(section, node, path) unless
            node.is_a?(CORE::Bibliography)
          add_normative_preface(section)
          section
        end

        # The bibliography entries of a references node: a Bibliography
        # block carries its entries directly; a bibliography-styled section
        # carries them among its children.
        def references_entries(node)
          return Array(node.entries) if node.respond_to?(:entries)

          Array(node.children).select do |child|
            child.is_a?(CORE::BibliographyEntry)
          end
        end

        # Whatever else a bibliography-styled section holds besides its
        # entries stays with the references section.
        def references_children(section, node, path)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child) || child.is_a?(CORE::BibliographyEntry)

            block(section, child, "#{path}/children/#{index}")
          end
        end

        # The ITU section_names_refs_cleanup titles references with the
        # normref / bibliography labels; a custom authored title is kept.
        def references_title(node, normative)
          title = node.respond_to?(:title) ? section_title(node).to_s.strip : ""
          default_titles = ["", "references", "bibliography",
                            "normative references", "informative references"]
          unless default_titles.include?(title.downcase)
            return title_element(title)
          end

          label_key = normative ? "normref" : "bibliography"
          label = document_label(label_key, document_language)
          title_element(label.to_s)
        end

        # Resolve every bibliography entry before the body is built: an
        # in-text citation reads its bibitem's rendered identifier, and a
        # term source reads the cited item's identifier.
        def prefetch_bibliography(body)
          each_bibliography(body) do |bibliography|
            Array(bibliography.entries).each do |entry|
              anchor = entry.anchor_name.to_s
              next if anchor.empty? || @bibitems.key?(anchor)

              @bibitems[anchor] = resolve_entry(entry)
            end
          end
        end

        def each_bibliography(node, &block)
          if node.is_a?(Array)
            node.each { |child| each_bibliography(child, &block) }
            return
          end
          return unless node.is_a?(CORE::Base)

          block.call(node) if node.is_a?(CORE::Bibliography)
          return unless node.respond_to?(:children)

          Array(node.children).each { |child| each_bibliography(child, &block) }
        end

        def resolve_entry(entry)
          item = reference_resolver.resolve(entry)
          item.extend(::Metanorma::Document::ReferenceAnchor) unless
            item.is_a?(::Metanorma::Document::ReferenceAnchor)
          item.id ||= "_#{Metanorma::Utils.random_uuid}"
          item
        end

        # A cross reference to a bibliography anchor is the citation eref.
        def reference_citation(target)
          bibitem_citeas(target)
        end

        def bibitem_citeas(target)
          item = @bibitems && @bibitems[target.to_s]
          return nil unless item

          identifier = Array(item.docidentifier).find(&:primary) ||
            Array(item.docidentifier).first
          return nil unless identifier

          identifier.content.to_s.gsub(" ", "\u00a0")
        end

        def bibliography_item(entry, _path)
          anchor = entry.anchor_name.to_s
          return @bibitems[anchor] if !anchor.empty? && @bibitems[anchor]

          resolve_entry(entry)
        end

        def add_normative_preface(references)
          return unless references.normative

          empty = references.references.empty?
          label = document_label(empty ? "norm_empty_pref" : "norm_with_refs_pref",
                                 document_language)
          return if label.nil? || label.empty?

          append(references, "p",
                 paragraph(CORE::ParagraphBlock.new(content: label),
                           "document/references/preface"))
        end

        # ---- boilerplate ----------------------------------------------------

        def boilerplate_for(root)
          path = boilerplate_template_path
          return nil unless path

          rendered = Liquid::Template.parse(
            File.read(path, encoding: "UTF-8"),
          ).render(boilerplate_template_vars(root))
          boilerplate_model(rendered)
        end

        def boilerplate_template_path
          path = File.expand_path("../boilerplate.adoc", __dir__)
          File.file?(path) ? path : nil
        end

        def boilerplate_template_vars(root)
          bibdata = root.bibdata
          {
            "blank" => "",
            "docyear" => boilerplate_docyear(bibdata),
            "doctype" => boilerplate_doctype_condition(bibdata),
            "doctype_display" => boilerplate_doctype(bibdata),
            "ip_notice_received" => boilerplate_ip_notice(bibdata),
            "unpublished" => boilerplate_unpublished?(root),
            "docnumber_provisional" => boilerplate_provisional(bibdata),
          }
        end

        def boilerplate_docyear(bibdata)
          Array(bibdata&.copyright).first&.from.to_s
        end

        def boilerplate_doctype(bibdata)
          code = bibdata&.ext&.doctype&.content.to_s
          return "" if code.empty?

          labels = @converter&.i18n&.get
          value = labels.is_a?(Hash) ? labels.dig("doctype_dict", code) : nil
          return value.to_s unless value.to_s.empty?

          code.split(/[- ]/).map(&:capitalize).join(" ")
        end

        # The boilerplate template's Recommendation conditions also match an
        # annex of a Recommendation (recommendation-annex).
        def boilerplate_doctype_condition(bibdata)
          value = boilerplate_doctype(bibdata)
          value.start_with?("Recommendation") ? "Recommendation" : value
        end

        def boilerplate_ip_notice(bibdata)
          value = bibdata&.ext&.ip_notice_received
          value.nil? ? "false" : value.to_s
        end

        # A recommendation is unpublished before its publication stage.
        def boilerplate_unpublished?(root)
          stage = root.bibdata&.status&.stage&.content.to_s.downcase
          %w[in-force-prepublished draft].include?(stage)
        end

        def boilerplate_provisional(bibdata)
          Array(bibdata&.docidentifier).find do |identifier|
            identifier.type == "ITU-provisional"
          end&.content
        end

        def boilerplate_model(rendered)
          core = ::Metanorma::Document::Builder::Source.parse(
            rendered, format: :asciidoc, resolve_includes: false,
          )
          boilerplate = ::Metanorma::Standoc::Document::Boilerplate.new
          Array(core.children).each_with_index do |node, index|
            next unless node.is_a?(CORE::SectionElement)

            element = node.title.to_s.strip
            attr_name = element.tr("-", "_").to_sym
            next unless boilerplate.class.attributes.key?(attr_name)

            append(boilerplate, element,
                   boilerplate_statement(node, "document/boilerplate/#{index}"))
          end
          boilerplate
        end

        def boilerplate_statement(node, path)
          statement = S::ContentSection.new
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              append(statement, "clause",
                     boilerplate_clause(child, "#{path}/#{index}"))
            elsif child.is_a?(CORE::ParagraphBlock)
              append(statement, "p",
                     boilerplate_paragraph(child, "#{path}/#{index}"))
            else
              block(statement, child, "#{path}/#{index}")
            end
          end
          statement
        end

        def boilerplate_clause(node, path)
          clause = S::ContentSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "normative",
            inline_header: false,
          )
          anchor = node.id.to_s
          clause.anchor = anchor unless anchor.empty?
          title = node.title.to_s.strip
          title = "" if title == "{blank}"
          clause.title = title_element(title) unless title.empty?
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              append(clause, "clause",
                     boilerplate_clause(child, "#{path}/#{index}"))
            elsif child.is_a?(CORE::ParagraphBlock)
              append(clause, "p",
                     boilerplate_paragraph(child, "#{path}/#{index}"))
            else
              block(clause, child, "#{path}/#{index}")
            end
          end
          clause
        end

        def boilerplate_paragraph(node, path)
          paragraph = C::Paragraphs::ParagraphBlock.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          align = node.attr("align")
          paragraph.alignment = align unless align.to_s.empty?
          inline_content(paragraph, node, path)
          paragraph
        end

        # ---- missing extension sections (recommendation doctype) ----------

        def insert_missing_sections?
          return false if @node&.attr?("legacy-do-not-insert-missing-sections")
          return false if @node&.attr("document-schema").to_s == "legacy"
          return false unless resolved_doctype == "recommendation"

          true
        end

        # The document doctype: the ITU default when the document states
        # none is a Recommendation.
        def resolved_doctype
          value = @node&.attr("doctype").to_s.strip.gsub(/\s+/, "-").downcase
          return "recommendation" if value.empty? || value == "article"

          value
        end

        def insert_missing_sections(root)
          insert_scope(root)
          insert_norm_ref(root)
          insert_terms(root)
          insert_symbols(root)
          insert_conventions(root)
        end

        def insert_scope(root)
          root.sections.clause ||= []
          return if root.sections.clause.any? { |c| c.type == "scope" }

          clause = extension_clause("scope", document_label("scope") || "Scope")
          insert_ordered_child(root.sections, "clause", clause, after: nil)
        end

        def extension_clause(type, title)
          clause = S::ClauseSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            type: type,
            obligation: "normative",
            inline_header: false,
          )
          clause.title = title_element(title) if title
          label = document_label("clause_empty", document_language)
          append(clause, "p",
                 paragraph(CORE::ParagraphBlock.new(content: label.to_s),
                           "document/#{type}/empty"))
          clause
        end

        def insert_norm_ref(root)
          root.bibliography ||= S::BibliographySection.new
          root.bibliography.references ||= []
          return if root.bibliography.references.any?(&:normative)

          references = S::StandardReferencesSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            normative: true,
            obligation: "informative",
          )
          references.title = title_element(
            document_label("normref", document_language) || "References"
          )
          root.bibliography.references.unshift(references)
        end

        def insert_terms(root)
          return if terms_container(root)

          terms = S::TermsSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "normative",
          )
          terms.title = title_element(
            document_label("termsdef", document_language) || "Definitions"
          )
          insert_ordered_child(root.sections, "terms", terms,
                               after: scope_clause(root))
        end

        def insert_symbols(root)
          return if definitions_nodes(root).any?

          definitions = S::DefinitionSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "normative",
          )
          definitions.title = title_element(
            document_label("symbolsabbrev", document_language) ||
              "Abbreviations and acronyms"
          )
          anchor = terms_anchor(root)
          if anchor
            insert_ordered_child(root.sections, "definitions", definitions,
                                 after: anchor)
          else
            append(root.sections, "definitions", definitions)
          end
        end

        def insert_conventions(root)
          return if root.sections.clause.any? { |c| c.type == "conventions" }

          clause = extension_clause(
            "conventions",
            document_label("conventions", document_language) || "Conventions",
          )
          anchor = definitions_anchor(root) || scope_clause(root)
          insert_ordered_child(root.sections, "clause", clause, after: anchor)
        end

        def insert_empty_clauses(root)
          each_terms_node(root.sections) do |terms|
            next if Array(terms.terms).any? || Array(terms.term_sections).any?
            next if Array(terms.paragraphs).any?

            add_label_paragraph(terms, "clause_empty", "terms")
          end
          each_definitions_node(root.sections) do |definitions|
            next if Array(definitions.definition_lists).any?
            next if Array(definitions.paragraphs).any?

            add_label_paragraph(definitions, "clause_empty", "definitions")
          end
        end

        def scope_clause(root)
          root.sections.clause.find { |c| c.type == "scope" }
        end

        def terms_container(root)
          Array(root.sections.terms).first ||
            root.sections.clause.find do |clause|
              clause.type == "terms" || clause_contains_terms?(clause)
            end
        end

        def terms_anchor(root)
          Array(root.sections.terms).first ||
            root.sections.clause.find { |clause| clause_contains_terms?(clause) } ||
            terms_container(root)
        end

        def definitions_anchor(root)
          Array(root.sections.definitions).first ||
            root.sections.clause.find do |clause|
              clause_contains_definitions?(clause)
            end
        end

        def definitions_nodes(root)
          list = Array(root.sections.definitions)
          Array(root.sections.clause).each do |clause|
            list.concat(clause_definitions(clause))
          end
          list
        end

        def clause_definitions(clause)
          list = Array(clause.definitions)
          Array(clause.clause).each do |child|
            list.concat(clause_definitions(child))
          end
          list
        end

        def clause_contains_terms?(clause)
          return true if Array(clause.terms).any?

          Array(clause.clause).any? do |child|
            child.type == "terms" || clause_contains_terms?(child)
          end
        end

        def clause_contains_definitions?(clause)
          return true if Array(clause.definitions).any?

          Array(clause.clause).any? do |child|
            clause_contains_definitions?(child)
          end
        end

        def each_terms_node(node, &block)
          return unless node.respond_to?(:terms)

          Array(node.terms).each do |terms|
            next unless terms.is_a?(S::TermsSection)

            block.call(terms)
            Array(terms.term_sections).each(&block)
          end
          return unless node.respond_to?(:clause)

          Array(node.clause).each { |clause| each_terms_node(clause, &block) }
        end

        def each_definitions_node(node, &block)
          return unless node.respond_to?(:definitions)

          Array(node.definitions).each do |definition|
            block.call(definition)
            each_definitions_node(definition, &block)
          end
          return unless node.respond_to?(:clause)

          Array(node.clause).each do |clause|
            each_definitions_node(clause, &block)
          end
        end

        # Insert +node+ into +container+'s ordered element sequence, after
        # +after+ (or first when nil), keeping the collection and the
        # LuaML element_order in step.
        def insert_ordered_child(container, element_name, node, after:)
          mapping = container.class.mappings_for(:xml)
          rule = mapping.elements.find do |item|
            item.name.to_s == element_name.to_s
          end
          raise ArgumentError,
                "#{container.class} cannot contain #{element_name}" unless rule

          attr = rule.to
          list = Array(container.public_send(attr))
          order = Array(container.element_order).dup
          position = ordered_insert_position(container, order, after)
          index = order[0...position].count do |entry|
            ordered_element_name(entry) == element_name.to_s
          end
          list.insert(index, node)
          order.insert(position, Lutaml::Xml::Element.new(
            "Element", element_name.to_s, node_type: :element,
          ))
          container.public_send("#{attr}=", list)
          container.element_order = order
          node
        end

        def ordered_insert_position(container, order, after)
          return 0 if after.nil?

          anchor = ordered_anchor_rule(container, after)
          return order.size if anchor.nil?

          anchor_list = Array(container.public_send(anchor.to))
          occurrence = anchor_list.index { |item| item.equal?(after) } || 0
          count = -1
          order.each_with_index do |entry, index|
            next unless ordered_element_name(entry) == anchor.name.to_s

            count += 1
            return index + 1 if count == occurrence
          end
          order.size
        end

        def ordered_anchor_rule(container, model)
          container.class.mappings_for(:xml).elements.find do |rule|
            definition = container.class.attributes[rule.to]
            next false unless definition&.collection?

            value = container.public_send(rule.to)
            list = value.is_a?(Array) ? value : Array(value)
            list.any? { |item| item.equal?(model) }
          end
        end

        def ordered_element_name(entry)
          entry.respond_to?(:name) ? entry.name.to_s : nil
        end

        # ---- ITU block conventions -----------------------------------------

        # ITU reads smart quotes back to straight quotes unless the document
        # sets :smartquotes:.
        def smart_text(text)
          value = super
          return value if @node&.attr("smartquotes").to_s == "true"

          value.gsub(/[\u2019\u2018\u201a\u201b]/, "'")
            .gsub(/[\u201c\u201d\u201e\u201f]/, '"')
        end

        # A `[pseudocode]` example block is a pseudocode figure; an empty
        # example block carries no content and is not rendered.
        def block(parent, node, path)
          return nil if empty_example?(node)
          return pseudocode_figure(parent, node, path) if pseudocode?(node)

          super
        end

        def empty_example?(node)
          node.is_a?(CORE::ExampleBlock) &&
            Array(node.children).empty? &&
            node.content.to_s.strip.empty? &&
            node.title.to_s.strip.empty?
        end

        def pseudocode?(node)
          return false unless node.is_a?(CORE::ExampleBlock)

          value = node.block_semantic_type.to_s
          value = section_style(node) if value.empty?
          value.split(/[ .]/).include?("pseudocode")
        end

        def pseudocode_figure(parent, node, path)
          klass = ["pseudocode"] + section_style(node).to_s.split(/\s+/)
          klass = klass.reject(&:empty?).uniq
          figure = C::AncillaryBlocks::FigureBlock.new(
            id: id(node, path),
            figure_class: klass.join(" "),
          )
          figure.unnumbered = true if unnumbered_block?(node)
          title = title_text(node.title) if node.title
          unless title.nil? || title.empty?
            figure.name = C::Inline::NameWithIdElement.new(
              id: "_#{Metanorma::Utils.random_uuid}", text: title,
            )
          end
          pseudocode_content(figure, node, path)
          append(parent, "figure", figure)
        end

        def unnumbered_block?(node)
          Array(node.element_attributes).any? do |attribute|
            attribute.name.to_s == "positional" &&
              attribute.value.to_s.include?("%unnumbered")
          end
        end

        def pseudocode_content(figure, node, path)
          children = Array(node.children).reject { |child| comment?(child) }
          inlines, blocks = children.partition do |child|
            child.is_a?(CORE::TextContent) ||
              child.is_a?(CORE::InlineElement)
          end
          unless inlines.empty?
            with_pseudocode do
              append(figure, "p",
                     paragraph(node, "#{path}/p", authored: false,
                                                  children: inlines))
            end
          end
          blocks.each_with_index do |child, index|
            block(figure, child, "#{path}/#{index}")
          end
          if children.empty? && !node.content.to_s.empty?
            append(figure, "p",
                   paragraph(node, "#{path}/p", authored: false))
          end
        end

        # ---- ITU ordered list attributes -----------------------------------

        # ITU lists carry `class` (the authored list style) and no type
        # (Converter#ol_attrs).
        def list_block(parent, node, path)
          return super unless node.marker_type == "ordered"

          list = C::Lists::OrderedList.new(id: id(node, path))
          list.class_attr = node.attr("class").to_s
          list.start = node.start.to_s if node.start
          Array(node.items).each_with_index do |item, index|
            append_list_item(list, item, "#{path}/items/#{index}")
          end
          append(parent, "ol", list)
        end

        def append_list_item(list, item, path)
          li = C::Lists::ListItem.new
          if item.id && !item.id.to_s.empty?
            li.id = "_#{Metanorma::Utils.random_uuid}"
            li.anchor = item.id
          end
          inlines, blocks = Array(item.children).partition do |child|
            inline_child?(child)
          end
          unless inlines.empty?
            append(li, "p",
                   paragraph(item, "#{path}/p", authored: false,
                                                children: inlines))
          end
          blocks.each_with_index do |child, index|
            block(li, child, "#{path}/blocks/#{index}")
          end
          block(li, item.nested_list, "#{path}/nested") if item.nested_list
          append(list, "li", li)
        end

        # ---- shared helpers -----------------------------------------------

        def document_title?(node)
          node.is_a?(CORE::HeaderElement) && node.document_title?
        end

        # ITU Cleanup#published?: a document is unpublished only at the
        # prepublication or draft stages.
        def extension_stage_published(root)
          declared = @node&.attr("docstage-published")
          unless declared.nil?
            return declared == "true" ? "true" : "false"
          end

          stage = root.bibdata&.status&.stage&.content.to_s.downcase
          %w[in-force-prepublished draft].include?(stage) ? "false" : "true"
        end

        def document_language
          @node&.attr("language")
        end

        def normalized_title(title)
          title.to_s.strip.downcase.sub(/\.\z/, "").strip
        end

        def section_title(node)
          node.respond_to?(:title) ? node.title.to_s.strip : ""
        end

        # The authored attribute of a section (or block) from its block
        # attribute list.
        def section_attr(node, name)
          return nil unless node.is_a?(CORE::Base)

          value = node.respond_to?(:attr) ? node.attr(name.to_s) : nil
          return value.to_s unless value.nil?
          return nil unless node.respond_to?(:attributes) &&
            node.attributes.respond_to?(:entries)

          entry = Array(node.attributes.entries).find do |item|
            item.key.to_s == name.to_s
          end
          entry&.value&.to_s
        end

        def section_style(node)
          value = section_attr(node, "style")
          value = section_attr(node, "role") if value.nil? || value.empty?
          value.to_s.strip.sub(/\A\./, "")
        end

        def section_obligation(node, default: "normative")
          value = section_attr(node, "obligation")
          return value unless value.nil? || value.empty?

          default
        end

        def title_element(text, node = nil, path = nil)
          authored = node&.respond_to?(:title) ? node.title.to_s.strip : nil
          if node && !Array(node.title_children).empty? &&
              (text.nil? || text.to_s.strip == authored)
            title = C::Inline::TitleWithAnnotationElement.new(
              id: "_#{Metanorma::Utils.random_uuid}",
            )
            inline_content(title, node, path || "document/title",
                           children: node.title_children)
            return title unless empty_title?(title)
          end
          value = title_text(text.to_s)
          return nil if value.empty? || value == "{blank}"

          title = C::Inline::TitleWithAnnotationElement.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          append(title, "#text", value)
          title
        end
      end
    end
  end
end
