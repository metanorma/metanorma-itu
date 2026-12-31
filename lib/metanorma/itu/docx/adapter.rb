# frozen_string_literal: true

# The ISO DOCX code alone: "metanorma-iso" would also load ISO's
# processor and its IsoDoc::WordConvert subclass, gone upstream.
require "metanorma/iso/docx"
require "metanorma/iso/docx/adapter"
require "moxml"
require "fileutils"
require "tmpdir"
require_relative "layout"
require_relative "template"
require_relative "metadata"
require_relative "draft_warning"
require_relative "list_labels"
require_relative "boilerplate_renderer"
require_relative "toc_builder"
require_relative "running_lines"
require_relative "paragraphs"
require_relative "pictures"
require_relative "cover"
require_relative "section_manager"
require_relative "preface_renderer"
require_relative "block_renderers"
require_relative "inline_renderer"
require_relative "term_renderer"
require_relative "reference_renderer"
require_relative "definition_list_renderer"
require_relative "formula_renderer"
require_relative "line_breaks"
require_relative "table_renderer"
require_relative "annex_renderer"

module Metanorma
  module Itu
    module Docx
      # ITU DOCX output: the ISO adapter for the document body, laid out and
      # styled as ITU's Word design, which the legacy Word assets in ../html
      # describe (metanorma/metanorma#1930; built as metanorma-ieee#911
      # built IEEE's). The styles, lists, page setup, title page and running
      # lines are derived from those assets at conversion time; no binary
      # template is committed.
      class Adapter < Metanorma::Iso::Docx::Adapter
        STYLE_MAPPING = File.join(__dir__, "style_mapping.yml")
        # Preface sections the ISO preface model does not keep.
        UNMODELLED_PREFACE = %w[acknowledgements executivesummary].freeze
        RENDERERS = {
          Metanorma::Document::Components::Tables::TableBlock => TableRenderer,
          Metanorma::Document::Components::Blocks::NoteBlock => NoteRenderer,
          Metanorma::Document::Components::AncillaryBlocks::ExampleBlock =>
            ExampleRenderer,
          Metanorma::Iso::Document::Terms::IsoTerm => TermRenderer,
          Metanorma::Iso::Document::Sections::IsoAnnexSection => AnnexRenderer,
          Metanorma::Document::Components::BibData::BibliographicItem =>
            ReferenceRenderer,
          # A references section's entries are metanorma-document
          # ReferenceItem models; parsing a bibitem yields the
          # ReferenceItemData object the wrapper class models.
          Metanorma::Document::ReferenceItem => ReferenceRenderer,
          Metanorma::Document::ReferenceItemData => ReferenceRenderer,
        }.freeze

        def initialize(**)
          super(style_mapping_config: STYLE_MAPPING, **)
        end

        # Always writes a DOCX package: +output_path+ should end in .docx.
        def convert(xml_input, output_path)
          warning = DraftWarning.new(ListLabels.fill(read(xml_input)))
          @xml = xml = warning.document
          @meta = Metadata.new(xml, warning.paragraphs)
          @layout = Layout.new(script: @meta.script, doctype: @meta[:doctype])
          with_template { super(xml, output_path) }
        end

        private

        def read(input)
          return input.to_s unless File.exist?(input.to_s)

          File.read(input, encoding: "utf-8")
        end

        # Windows cannot delete the template while a reader of it has not
        # let go, which must not fail a conversion already written.
        def with_template
          dir = Dir.mktmpdir("itu-docx")
          lines = RunningLines.new(@meta, @layout.stylesheet).to_h
          @template_path = Template.new(@layout, lines)
            .write(File.join(dir, "template.docx"))
          @template_root = @template_margins = @template_references = nil
          yield
        ensure
          FileUtils.remove_entry(dir, true) if dir
        end

        def build_core_state(doc)
          super
          pictures = Pictures.new(@context, @layout.text_height)
          @inline_renderer =
            InlineRenderer.new(@context, @resolver, doc, pictures)
        end

        def build_internal_renderers
          super
          @image_renderer = new_renderer(ImageRenderer)
          @definition_list_renderer = new_renderer(DefinitionListRenderer)
          @formula_renderer =
            FormulaRenderer.new(@resolver, @inline_renderer,
                                context: @context, walker: @walker)
        end

        def build_top_level_renderers
          super
          @section_manager =
            SectionManager.new(@resolver, @header_footer_renderer, @layout)
          @boilerplate_renderer =
            BoilerplateRenderer.new(@resolver, @inline_renderer) do |block, doc|
              dispatch(block, doc)
            end
          @toc_builder = TocBuilder.new(@resolver, @inline_renderer, @context,
                                        @meta.page_label)
        end

        def build_registry
          super
          RENDERERS.each do |model, renderer|
            @registry.register(model, new_renderer(renderer))
          end
        end

        def register_figure(registry)
          registry.register(
            Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
            new_renderer(FigureRenderer,
                         image_renderer: @image_renderer.method(:call)),
          )
        end

        def build_zone_renderers
          super
          @preface_renderer = PrefaceRenderer.new(
            resolver: @resolver, context: @context,
            inline_renderer: @inline_renderer, walker: @walker,
            contents: ->(doc) { @toc_builder.render(@model, doc) },
            sections: unmodelled_preface_sections
          )
        end

        # The preface sections the ISO preface model drops, parsed as
        # clauses, by element name.
        def unmodelled_preface_sections
          xml = Moxml.parse(@xml, strict: false)
          UNMODELLED_PREFACE.to_h do |name|
            nodes = xml.xpath("/*/*[local-name()='preface']" \
                              "/*[local-name()='#{name}']")
            [name.to_sym, nodes.map { |node| clause_model(node) }]
          end
        end

        def clause_model(node)
          node = namespaced(node)
          node.name = "clause"
          Metanorma::Iso::Document::Sections::IsoClauseSection
            .from_xml(Ooxml.unindented(node))
        end

        # A copy of +node+ that carries the document's namespace, for a
        # model to parse on its own.
        def namespaced(node)
          node = node.dup
          ns = node.document.root.namespace
          node.default_namespace = ns.href if ns
          node
        end

        # The legacy Word page order: title page; intro page, boilerplate and
        # the rest of the preface (WordSection2); the body (WordSection3),
        # whose title lines the Presentation XML carries at the head of its
        # sections.
        def visit_root(model, doc)
          @model = model
          @context.in_amendment =
            Metanorma::Iso::Docx::AmendmentDoctype.amendment?(model)
          model.annotation_container and
            @comment_renderer.render(model.annotation_container, doc)
          @section_manager.template_references = @template_references || {}
          cover(doc)
          front_matter(model, doc)
          body(model, doc)
          LineBreaks.new(@layout.stylesheet).clean(doc.model.body)
        end

        def cover(doc)
          @pages = Cover.new(@meta, @layout)
          @pages.render(doc) or return
          @section_manager.insert_cover_section(doc)
        end

        def front_matter(model, doc)
          @context.text_width = @section_manager.text_width(:front)
          @pages.render_intro(doc) { |id| box(id, model, doc) }
          @preface_renderer.render(model.preface, doc) if model.preface
          one_section? or @section_manager.insert_front_matter_section(doc)
        end

        # A box of the intro page: a part of the boilerplate or a section of
        # the preface.
        def box(id, model, doc)
          if (statement = id[/\Aboilerplate-(\w+)-destination\z/, 1])
            @boilerplate_renderer
              .render_statement(statement, model.boilerplate, doc)
          elsif model.preface
            @preface_renderer.render_box(id, model.preface, doc)
          end
        end

        # A contribution runs on from its front matter to its body.
        def one_section?
          @meta.doctype == "contribution"
        end

        def body(model, doc)
          @context.text_width = @section_manager.text_width(:body)
          title_lines(doc)
          visit_sections(model.sections, doc) if model.sections
          back_matter(model, doc)
          @section_manager
            .apply_body_section(doc, one_section? ? :front : :body)
        end

        def back_matter(model, doc)
          model.annex&.each { |a| dispatch(a, doc) }
          visit_bibliography(model.bibliography, doc) if model.bibliography
          @colophon_renderer.render(model.colophon, doc) if model.colophon
          @indexsect_renderer.render(model.indexsect, doc) if model.indexsect
        end

        # The title lines Presentation XML puts at the head of the sections
        # (zzSTDTitle1, zzSTDTitle2), which the ISO paragraph renderer skips:
        # styled from their class, their content (footnotes included)
        # written by the ISO inline renderer.
        def title_lines(doc)
          paragraphs = Paragraphs.new(@layout.stylesheet)
          title_nodes.each do |node|
            para = Uniword::Builder::ParagraphBuilder.new
            para.model.properties =
              paragraphs.paragraph(node, runs: false).properties
            @inline_renderer.render(paragraph_model(node), para)
            doc << para
          end
        end

        def title_nodes
          xml = Moxml.parse(@xml, strict: false)
          xml.xpath("/*/*[local-name()='sections']/*[local-name()='p']" \
                    "[starts-with(@class, 'zzSTDTitle')]")
            .sort_by { |p| p["displayorder"].to_i }
        end

        def paragraph_model(node)
          Metanorma::Document::Components::Paragraphs::ParagraphBlock
            .from_xml(Ooxml.unindented(namespaced(node)))
        end

        def apply_custom_properties(_model, _doc); end

        def apply_custom_xml(_doc); end
      end
    end
  end
end
