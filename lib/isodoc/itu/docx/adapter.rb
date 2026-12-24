# frozen_string_literal: true

require "metanorma-iso"
require "isodoc/iso/docx/adapter"
require "fileutils"
require "tmpdir"
require_relative "layout"
require_relative "template"
require_relative "metadata"
require_relative "running_lines"
require_relative "paragraphs"
require_relative "cover"
require_relative "section_manager"
require_relative "preface_renderer"
require_relative "block_renderers"
require_relative "inline_renderer"

module IsoDoc
  module Itu
    module Docx
      # ITU DOCX output: the ISO adapter for the document body, laid out and
      # styled as ITU's Word design, which the legacy Word assets in ../html
      # describe (metanorma/metanorma#1930; built as metanorma-ieee#911
      # built IEEE's). The styles, lists, page setup, title page and running
      # lines are derived from those assets at conversion time; no binary
      # template is committed.
      class Adapter < IsoDoc::Iso::Docx::Adapter
        STYLE_MAPPING = File.join(__dir__, "style_mapping.yml")
        # Preface sections the ISO preface model does not keep.
        UNMODELLED_PREFACE = %w[acknowledgements executivesummary].freeze

        def initialize(**)
          super(style_mapping_config: STYLE_MAPPING, **)
        end

        # Always writes a DOCX package: +output_path+ should end in .docx.
        def convert(xml_input, output_path)
          xml = read(xml_input)
          @xml = xml
          @meta = Metadata.new(xml)
          @layout = Layout.new(script: @meta.script, doctype: @meta[:doctype])
          @running_lines = nil
          with_template { super(xml, output_path) }
        end

        def convert_model(*)
          raise NotImplementedError, "ITU DOCX is converted from XML"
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
          @template_path = Template.new(@layout)
            .write(File.join(dir, "template.docx"))
          @template_root = @template_margins = @template_references = nil
          yield
        ensure
          FileUtils.remove_entry(dir, true) if dir
        end

        def build_core_state(doc)
          super
          @inline_renderer = InlineRenderer.new(@context, @resolver, doc)
        end

        def build_top_level_renderers
          super
          @section_manager =
            SectionManager.new(@resolver, @header_footer_renderer, @layout)
        end

        def build_registry
          super
          @registry.register(
            Metanorma::Document::Components::Tables::TableBlock,
            new_renderer(TableRenderer),
          )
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
          xml = Nokogiri::XML(@xml, &:huge)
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
            .from_xml(node.to_xml)
        end

        # A copy of +node+ that carries the document's namespace, for a
        # model to parse on its own.
        def namespaced(node)
          node = node.dup
          ns = node.document.root.namespace
          node.default_namespace = ns.href if ns
          node
        end

        # The legacy Word page order: title page; boilerplate and preface
        # (WordSection2); the body (WordSection3), whose title lines the
        # Presentation XML carries at the head of its sections.
        def visit_root(model, doc)
          @model = model
          @context.in_amendment =
            IsoDoc::Iso::Docx::AmendmentDoctype.amendment?(model)
          model.annotation_container and
            @comment_renderer.render(model.annotation_container, doc)
          @section_manager.template_margins = @template_margins || {}
          @section_manager.template_references = @template_references || {}
          cover(doc)
          front_matter(model, doc)
          body(model, doc)
        end

        def cover(doc)
          @pages = Cover.new(@meta, @layout.stylesheet)
          @pages.render(doc) or return
          @section_manager.insert_cover_section(doc)
        end

        def front_matter(model, doc)
          @context.text_width = @section_manager.text_width(:front)
          @boilerplate_renderer.render_license(model.boilerplate, doc)
          @boilerplate_renderer.render_copyright(model.boilerplate, doc)
          @preface_renderer.render(model.preface, doc) if model.preface
          @pages.render_intro(doc)
          @section_manager.insert_front_matter_section(doc, **running_lines)
        end

        def body(model, doc)
          @context.text_width = @section_manager.text_width(:body)
          title_lines(doc)
          visit_sections(model.sections, doc) if model.sections
          back_matter(model, doc)
          @section_manager.apply_body_section(doc, **running_lines)
        end

        def back_matter(model, doc)
          model.annex&.each { |a| dispatch(a, doc) }
          visit_bibliography(model.bibliography, doc) if model.bibliography
          @colophon_renderer.render(model.colophon, doc) if model.colophon
          @indexsect_renderer.render(model.indexsect, doc) if model.indexsect
        end

        # The title lines Presentation XML puts at the head of the sections
        # (zzSTDTitle1, zzSTDTitle2, supertitle), which the section models
        # do not hold: styled from their class, their content (footnotes
        # included) written by the ISO inline renderer.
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
          xml = Nokogiri::XML(@xml, &:huge)
          xml.xpath("/*/*[local-name()='sections']/*[local-name()='p']")
            .sort_by { |p| p["displayorder"].to_i }
        end

        def paragraph_model(node)
          Metanorma::Document::Components::Paragraphs::ParagraphBlock
            .from_xml(namespaced(node).to_xml)
        end

        def running_lines
          @running_lines ||= begin
            lines = RunningLines.new(@meta)
            { header_text: lines.header, copyright_text: lines.footer }
          end
        end

        def apply_custom_properties(_model, _doc); end

        def apply_custom_xml(_doc); end
      end
    end
  end
end
