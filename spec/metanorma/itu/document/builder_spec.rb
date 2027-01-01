# frozen_string_literal: true

# Self-contained: avoids pulling in the gem's full spec_helper (which
# may load unrelated code with pre-existing pubid-* dependency issues).
require "bundler/setup"
require "metanorma-itu"
require "metanorma/itu"

# The ITU document builder over typed Ceradoc CoreModel nodes: the Relaton
# ITU bibliographic record, the ITU section conventions (abstract, preface,
# scope, terms and definitions, references, annex), the ITU boilerplate and
# the recommendation extension sections.
RSpec.describe Metanorma::Itu::Document::Builder do
  let(:core) { Ceradoc::CoreModel }
  let(:attributes) do
    {
      "bureau" => "T",
      "docnumber" => "A.8",
      "doctype" => "recommendation",
      "published-date" => "2008-10-01",
      "copyright-year" => "2008",
      "status" => "published",
      "language" => "en",
      "mn-document-class" => "itu",
    }
  end
  let(:node) { Metanorma::Document::Builder::Attributes.new(attributes) }
  let(:converter) { Metanorma::Document::Builder::FlavorConverter.for(:itu, node) }

  def paragraph(text)
    core::ParagraphBlock.new(children: [core::TextContent.new(text: text)])
  end

  def section(title, children, attrs: {}, level: 1)
    entries = attrs.map do |name, value|
      core::MetadataEntry.new(key: name.to_s, value: value.to_s)
    end
    core::SectionElement.new(
      title: title, level: level, children: children,
      attributes: (core::Metadata.new(entries: entries) unless entries.empty?),
    )
  end

  def build(*children, attributes: nil)
    node = attributes ?
      Metanorma::Document::Builder::Attributes.new(attributes) : self.node
    converter = Metanorma::Document::Builder::FlavorConverter.for(:itu, node)
    document = core::DocumentElement.new(
      title: "Alternative approval process", children: children,
    )
    described_class.build(document,
                          root_class: Metanorma::Itu::Document::Root,
                          converter: converter, node: node)
  end

  def scope_clause(root)
    root.sections.clause.find { |c| c.title&.text&.join == "Scope" }
  end

  describe "the ITU bibliographic record" do
    let(:root) { build(section("Scope", [paragraph("The scope.")])) }
    let(:bibdata) { root.bibdata }

    it "builds a Relaton ITU item with the ITU identifiers" do
      expect(bibdata).to be_a(Relaton::Itu::ItemData)
      ids = bibdata.docidentifier.map { |i| [i.type, i.content] }
      expect(ids).to include(["ITU", "ITU-T A.8"],
                             ["ITU-lang", "ITU-T A.8-E"],
                             ["ITU-lang-long", "ITU-T A.8-E"])
      expect(bibdata.docidentifier.first.primary).to be true
      expect(bibdata.docnumber).to eq("A.8")
      expect(bibdata.title.first.content)
        .to eq("Alternative approval process")
      expect(bibdata.title.first.language).to eq("en")
      expect(bibdata.title.first.type).to eq("main")
      expect(bibdata.date.first.type).to eq("published")
      expect(bibdata.date.first.at.to_s).to eq("2008-10-01")
    end

    it "states the contributors, status and copyright" do
      roles = bibdata.contributor.filter_map { |c| c.role.first.type }
      expect(roles).to eq(%w[author author publisher])
      author = bibdata.contributor.first
      expect(author.organization.name.first.content)
        .to eq("International Telecommunication Union")
      expect(author.organization.abbreviation.content).to eq("ITU")
      publisher = bibdata.contributor.last
      expect(publisher.role.first.type).to eq("publisher")
      expect(bibdata.status.stage.content).to eq("published")
      expect(bibdata.copyright.first.from).to eq("2008")
      expect(bibdata.language).to eq(["en"])
      expect(bibdata.script).to eq(["Latn"])
    end

    it "carries the ITU extension: doctype, structured identifier, study period" do
      expect(bibdata.ext.doctype.content).to eq("recommendation")
      expect(bibdata.ext.flavor).to eq("itu")
      identifier = bibdata.ext.structuredidentifier
      expect(identifier.bureau).to eq("T")
      expect(identifier.docnumber).to eq("A.8")
      expect(bibdata.ext.ip_notice_received).to be false
      expect(bibdata.ext.studyperiod.start.to_i % 2).to eq(0)
      expect(bibdata.ext.studyperiod.end).to eq(
        (bibdata.ext.studyperiod.start.to_i + 2).to_s,
      )
      expect(bibdata.ext.schema_version).to be_nil
      expect(bibdata.schema_version).to be_nil
    end

    it "reads a subtitle, the series and the recommendation identifier" do
      attrs = attributes.merge(
        "subtitle" => "(2000; 2004)",
        "series" => "A: ORGANIZATION OF THE WORK OF ITU-T",
        "series1" => "Secondary series",
        "recommendationnumber" => "ITU-T A.8/A.9",
        "keywords" => "approval, procedures",
      )
      root = build(section("Scope", [paragraph("The scope.")]),
                   attributes: attrs)
      titles = root.bibdata.title.map { |t| [t.type, t.content] }
      expect(titles).to include(["subtitle", "(2000; 2004)"])
      expect(root.bibdata.series.map(&:type)).to eq(%w[main secondary])
      expect(root.bibdata.series.first.title.first.content)
        .to eq("A: ORGANIZATION OF THE WORK OF ITU-T")
      expect(root.bibdata.docidentifier.map(&:type))
        .to include("ITU-Recommendation")
      expect(root.bibdata.keyword.map { |k| k.vocab.first.content })
        .to eq(%w[Approval procedures])
    end

    it "names the committee as an author organization with subdivisions" do
      attrs = attributes.merge(
        "bureau" => "T", "group" => "12", "grouptype" => "study-group",
      )
      root = build(section("Scope", [paragraph("The scope.")]),
                   attributes: attrs)
      committee = root.bibdata.contributor.find do |c|
        c.role.first.description&.first&.content == "committee"
      end
      expect(committee.role.first.type).to eq("author")
      org = committee.organization
      expect(org.name.first.content)
        .to eq("International Telecommunication Union")
      expect(org.abbreviation.content).to eq("ITU")
      expect(org.subdivision.map(&:type)).to eq(%w[Bureau Group])
      expect(org.subdivision.map(&:subtype)).to eq([nil, "study-group"])
      expect(org.subdivision.map { |s| s.name.first.content })
        .to eq(%w[T 12])
    end

    it "reads a rapporteur as an editor with affiliation and contact" do
      attrs = attributes.merge(
        "fullname" => "Jens Berger",
        "affiliation" => "Rohde & Schwarz",
        "address" => "Switzerland",
        "role" => "rapporteur",
        "phone" => "+41 32 686 6565",
        "fax" => "+41 32 686 6566",
        "email" => "jens.berger@example.com",
      )
      root = build(section("Scope", [paragraph("The scope.")]),
                   attributes: attrs)
      person_contributor = root.bibdata.contributor.find(&:person)
      expect(person_contributor.role.first.type).to eq("editor")
      person = person_contributor.person
      expect(person.name.completename.content).to eq("Jens Berger")
      affiliation = person.affiliation.first
      expect(affiliation.organization.name.first.content)
        .to eq("Rohde & Schwarz")
      expect(affiliation.organization.address.first.formatted_address)
        .to eq("Switzerland")
      expect(person.phone.map { |p| [p.type, p.content] })
        .to eq([[nil, "+41 32 686 6565"], ["fax", "+41 32 686 6566"]])
      expect(person.email).to eq(["jens.berger@example.com"])
    end

    it "reads the meeting and resolution attributes into the extension" do
      attrs = attributes.merge(
        "doctype" => "resolution",
        "meeting" => "WORLD TELECOMMUNICATION STANDARDIZATION ASSEMBLY",
        "meeting-acronym" => "WTSA-16",
        "meeting-place" => "Hammamet",
        "meeting-date" => "2016-10-25/2016-11-03",
      )
      root = build(section("Scope", [paragraph("The scope.")]),
                   attributes: attrs)
      ext = root.bibdata.ext
      expect(ext.doctype.content).to eq("resolution")
      expect(ext.meeting.content)
        .to eq("WORLD TELECOMMUNICATION STANDARDIZATION ASSEMBLY")
      expect(ext.meeting.acronym).to eq("WTSA-16")
      expect(ext.meeting_place).to eq("Hammamet")
      expect(ext.meeting_date.from).to eq("2016-10-25")
      expect(ext.meeting_date.to).to eq("2016-11-03")
    end
  end

  describe "the document conventions" do
    it "places the abstract in the preface and copies it into the bibdata" do
      root = build(
        section("Summary", [paragraph("The abstract text.")],
                attrs: { "style" => "abstract" }),
        section("Scope", [paragraph("The scope.")]),
      )
      abstract = root.preface.abstract
      expect(abstract).to be_a(Metanorma::Standoc::Document::Sections::Abstract)
      expect(abstract.title.text.join).to eq("Summary")
      expect(root.bibdata.abstract.first.content).to include(
        "The abstract text.",
      )
    end

    it "places a preface clause in the preface with its source type" do
      root = build(
        section("Source", [paragraph("Prepared by TSAG.")],
                attrs: { "style" => "preface" }),
        section("Scope", [paragraph("The scope.")]),
      )
      clause = root.preface.content.first
      expect(clause.type).to eq("source")
      expect(clause.obligation).to eq("informative")
      expect(clause.inline_header).to be false
      expect(root.sections.clause.map(&:type)).to include("scope")
    end

    it "builds a typed scope clause with the ITU clause attributes" do
      root = build(section("Scope", [paragraph("The scope.")]))
      clause = scope_clause(root)
      expect(clause.type).to eq("scope")
      expect(clause.obligation).to eq("normative")
      expect(clause.inline_header).to be false
      expect(clause.title.text.join).to eq("Scope")
    end

    it "builds an appendix as an annex" do
      root = build(
        section("Scope", [paragraph("The scope.")]),
        section("Annex Title", [paragraph("Annex text.")],
                attrs: { "style" => "appendix", "obligation" => "informative" }),
      )
      annex = root.annex.first
      expect(annex.obligation).to eq("informative")
      expect(annex.inline_header).to be false
      expect(annex.title.text.join).to eq("Annex Title")
    end

    it "builds references from a bibliography block, normative by title" do
      entry = core::BibliographyEntry.new(
        anchor_name: "p863", document_id: "nofetch(ITU-T P.863)",
        ref_text: "Perceptual objective listening quality prediction",
      )
      bibliography = core::Bibliography.new(
        title: "References", entries: [entry],
      )
      root = build(
        section("Scope", [paragraph("The scope.")]),
        bibliography,
      )
      references = root.bibliography.references.first
      expect(references.normative).to be true
      expect(references.obligation).to eq("informative")
      expect(references.title.text.join).to eq("References")
      expect(references.p.first.text.join).to eq(
        "The following ITU-T Recommendations and other references contain " \
        "provisions which, through reference in this text, constitute " \
        "provisions of this Recommendation. At the time of publication, " \
        "the editions indicated were valid. All Recommendations and other " \
        "references are subject to revision; users of this Recommendation " \
        "are therefore encouraged to investigate the possibility of " \
        "applying the most recent edition of the Recommendations and other " \
        "references listed below. A list of the currently valid ITU-T " \
        "Recommendations is regularly published. The reference to a " \
        "document within this Recommendation does not give it, as a " \
        "stand-alone document, the status of a Recommendation.",
      )
      item = references.references.first
      expect(item.anchor).to eq("p863")
      expect(item.docidentifier.map(&:content)).to include("ITU-T P.863")
    end

    it "reads the entries of a bibliography-styled section" do
      entry = core::BibliographyEntry.new(
        anchor_name: "wto", document_id: "nofetch(ITU-T X.1)",
        ref_text: "WTO reference text.",
      )
      references_node = section(
        "References", [entry],
        attrs: { "style" => "bibliography", "heading" => "Bibliography" },
      )
      root = build(references_node)
      references = root.bibliography.references.find { |r| !r.normative }
      expect(references.normative).to be false
      expect(references.title.text.join).to eq("Bibliography")
      expect(references.references.first.anchor).to eq("wto")
    end

    it "keeps a custom bibliography title" do
      entry = core::BibliographyEntry.new(
        anchor_name: "b-ASM", document_id: "nofetch(b-ASM)",
        ref_text: "Blass, A. and Gurevich, Y. (2003).",
      )
      references_node = section(
        "Bibliographical references (for this annex only)", [entry],
        attrs: { "style" => "bibliography", "heading" => "Bibliography" },
      )
      root = build(references_node)
      references = root.bibliography.references.find { |r| !r.normative }
      expect(references.title.text.join)
        .to eq("Bibliographical references (for this annex only)")
    end

    it "builds the ITU terms and definitions model" do
      definitions = section("Definitions", [
        section("Terms defined elsewhere", [
          section("local clock", [
            paragraph("A local source of time."),
            core::ParagraphBlock.new(
              children: [core::CrossReferenceElement.new(target: "x743")],
            ),
          ]),
        ]),
        section("Terms defined in this Recommendation", [
          section("remote clock", [paragraph("A remote source of time.")]),
        ]),
      ])
      abbreviations = section("Abbreviations and acronyms", [
        core::DefinitionList.new(items: [
          core::DefinitionItem.new(term: "CM", definitions: ["Cable Modem"]),
        ]),
      ])
      root = build(definitions, abbreviations)
      clause = root.sections.clause.find { |c| c.type == "terms" }
      expect(clause.title.text.join).to eq("Definitions")
      external = clause.terms.find { |t| t.type == "external" }
      expect(external).to be_a(
        Metanorma::Standoc::Document::Sections::TermsSection,
      )
      expect(external.title.text.join).to eq("Terms defined elsewhere")
      expect(external.paragraphs.first.text.join)
        .to eq("This Recommendation uses the following terms defined elsewhere:")
      term_model = external.terms.first
      expect(term_model.anchor).to eq("term-local-clock")
      name = term_model.preferred.first.expression.name.first
      expect(Array(name.text).join).to eq("local clock")
      verbal = term_model.definition.first.verbalexpression
      expect(verbal.paragraph.first.text.join)
        .to eq("A local source of time.")
      expect(term_model.source.first.origin.bibitemid).to eq("x743")
      internal = clause.terms.find { |t| t.type == "internal" }
      expect(internal.title.text.join)
        .to eq("Terms defined in this recommendation")
      definitions_section = root.sections.definitions.first
      expect(definitions_section.title.text.join)
        .to eq("Abbreviations and acronyms")
      dt = definitions_section.definition_lists.first.dt.first
      expect(dt.id).to start_with("_")
      expect(dt.anchor).to eq("symbol-CM")
    end

    it "places a source-only term's source under its preferred designation" do
      definitions = section("Definitions", [
        section("Terms defined elsewhere", [
          section("mean opinion score", [
            core::ParagraphBlock.new(
              children: [core::CrossReferenceElement.new(target: "x743")],
            ),
          ]),
        ]),
      ])
      root = build(definitions)
      clause = root.sections.clause.find { |c| c.type == "terms" }
      term_model = clause.terms.first.terms.first

      expect(term_model.source).to be_nil
      expect(term_model.preferred.first.sources.first.origin.bibitemid)
        .to eq("x743")
    end

    it "carries a table in an ITU term definition" do
      table = core::Table.new(
        title: "Arrangement of elements",
        cols: %w[1 1],
        rows: [
          core::TableRow.new(
            cells: [
              core::TableCell.new(content: "Element"),
              core::TableCell.new(content: "Clause number"),
            ],
            header: true,
          ),
        ],
      )
      term = section("amendment", [paragraph("A change."), table])
      root = build(section("Definitions", [
        section("Terms defined elsewhere", [term]),
      ]))
      clause = root.sections.clause.find { |c| c.type == "terms" }
      term_model = clause.terms.first.terms.first
      verbal = term_model.definition.first.verbalexpression
      expect(verbal).to be_a(Metanorma::Itu::Document::Terms::VerbalExpression)
      expect(verbal.paragraph.first.text.join).to eq("A change.")
      expect(verbal.table.first)
        .to be_a(Metanorma::Document::Components::Tables::TableBlock)
      expect(verbal.element_order.map(&:name)).to include("table")
    end

    it "adds the recommendation extension sections when missing" do
      root = build(
        section("Body", [paragraph("The body.")],
                attrs: { "style" => "preface" }),
      )
      types = root.sections.clause.map(&:type)
      expect(types).to include("scope", "conventions")
      expect(root.sections.terms.map { |t| t.title.text.join })
        .to eq(["Definitions"])
      expect(root.sections.definitions.first.title.text.join)
        .to eq("Abbreviations and acronyms")
      expect(root.sections.terms.first.paragraphs.first.text.join).to eq("None.")
      expect(root.bibliography.references.first.normative).to be true
      expect(root.bibliography.references.first.title.text.join)
        .to eq("References")
      scope = root.sections.clause.find { |c| c.type == "scope" }
      expect(scope.paragraphs.first.text.join).to eq("None.")
      expect(scope.title.text.join).to eq("Scope")
    end

    it "leaves the extension sections out for a legacy document" do
      attrs = attributes.merge("legacy-do-not-insert-missing-sections" => "")
      root = build(section("Scope", [paragraph("The scope.")]),
                   attributes: attrs)
      expect(root.sections.clause.map(&:type)).to eq(["scope"])
      expect(Array(root.sections.terms)).to be_empty
      expect(root.bibliography).to be_nil
    end
  end

  describe "ITU block conventions" do
    it "builds a pseudocode example block as a pseudocode figure" do
      block = core::ExampleBlock.new(
        block_semantic_type: "pseudocode",
        children: [paragraph("if a then b")],
      )
      root = build(section("Scope", [block]))
      figure = scope_clause(root).figures.first
      expect(figure.figure_class).to eq("pseudocode")
      expect(figure.p.first.text.join).to eq("if a then b")
    end

    it "carries the list class attribute and no type on ordered lists" do
      list = core::ListBlock.new(
        marker_type: "ordered",
        element_attributes: [
          core::ElementAttribute.new(name: "class", value: "steps"),
        ],
        items: [core::ListItem.new(
          children: [core::TextContent.new(text: "First step")],
        )],
      )
      root = build(section("Scope", [list]))
      ol = scope_clause(root).ordered_lists.first
      expect(ol.class_attr).to eq("steps")
      expect(ol.type).to be_nil
    end

    it "turns smart quotes into straight quotes unless smartquotes is set" do
      root = build(section("Scope", [
        paragraph("The Director\u2019s \u201cnotice\u201d."),
      ]))
      expect(scope_clause(root).paragraphs.first.text.join)
        .to eq("The Director's \"notice\".")
      attrs = attributes.merge("smartquotes" => "true")
      root = build(section("Scope", [
        paragraph("The Director\u2019s \u201cnotice\u201d."),
      ]), attributes: attrs)
      expect(scope_clause(root).paragraphs.first.text.join)
        .to eq("The Director\u2019s \u201cnotice\u201d.")
    end

    it "marks untitled nested clauses of a resolution inline-header" do
      attrs = attributes.merge("doctype" => "resolution")
      root = build(
        section("Main", [
          section("{blank}", [paragraph("Untitled body.")], level: 2),
        ]),
        attributes: attrs,
      )
      outer = root.sections.clause.find { |c| c.title&.text&.join == "Main" }
      inner = outer.clause.first
      expect(inner.inline_header).to be true
      expect(inner.title).to be_nil
    end

    it "links a bibliography citation as an eref with its identifier" do
      entry = core::BibliographyEntry.new(
        anchor_name: "a8", document_id: "nofetch(ITU-T A.8)", ref_text: "A.8",
      )
      bibliography = core::Bibliography.new(
        title: "References", entries: [entry],
      )
      xref = core::CrossReferenceElement.new(target: "a8")
      root = build(
        section("Scope", [
          core::ParagraphBlock.new(
            children: [core::TextContent.new(text: "See "), xref],
          ),
        ]),
        bibliography,
      )
      paragraph = scope_clause(root).paragraphs.first
      eref = paragraph.eref.first
      expect(eref.bibitemid).to eq("a8")
      expect(eref.citeas).to eq("ITU-T\u00a0A.8")
    end
  end

  describe "the ITU boilerplate" do
    it "builds the recommendation boilerplate statements" do
      root = build(section("Scope", [paragraph("The scope.")]))
      boilerplate = root.boilerplate
      expect(boilerplate).not_to be_nil
      expect(boilerplate.copyright_statement).not_to be_empty
      expect(boilerplate.license_statement).not_to be_empty
      expect(boilerplate.legal_statement).not_to be_empty
      copyright = boilerplate.copyright_statement.first.subsection.first
      expect(copyright.paragraphs.map { |p| p.text.join })
        .to include("\u00a9 ITU 2008")
      license = boilerplate.license_statement.first.subsection.first
      expect(license.title.text.join).to eq("INTELLECTUAL PROPERTY RIGHTS")
      legal = boilerplate.legal_statement.first.subsection.first
      expect(legal.title.text.join).to eq("FOREWORD")
      expect(legal.subsection.first.title.text.join).to eq("NOTE")
    end
  end

  describe "the ITU tables" do
    it "centres header cells in a table head" do
      cell = core::TableCell.new(
        children: [core::TextContent.new(text: "A")],
      )
      header_row = core::TableRow.new(cells: [cell], header: true)
      table = core::Table.new(rows: [header_row])
      root = build(section("Scope", [table]))
      th = scope_clause(root).tables.first.thead.tr.first.th.first
      expect(th.align).to eq("center")
    end
  end

  describe "the ITU term designation sources" do
    it "serializes designation sources as source elements" do
      terms = Metanorma::Standoc::Document::Terms
      source = terms::TermSource.new(status: "identical",
                                     type: "authoritative")
      designation = terms::Designation.new(sources: [source])
      xml = designation.to_xml
      expect(xml).to include("<source")
      expect(xml).not_to include("<sources")
    end
  end
end
