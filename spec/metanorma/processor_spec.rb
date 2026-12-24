require "spec_helper"
require "metanorma-core"

# RSpec.describe Asciidoctor::Csand do
RSpec.describe Metanorma::Itu::Processor do
  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Itu::Processor)
  processor = registry.find_processor(:itu)

  it "registers against metanorma" do
    expect(processor).not_to be nil
  end

  it "registers output formats against metanorma" do
    expect(processor.output_formats.sort).to eq [[:doc, "docx"], [:docx, "docx"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
  end

  it "routes :docx to Metanorma::Docx" do
    allow(Metanorma::Docx).to receive(:convert)
    processor.output("<xml/>", "in.xml", "out.docx", :docx)
    expect(Metanorma::Docx).to have_received(:convert)
      .with("<xml/>", "out.docx")
  end

  it "routes :doc to Metanorma::Docx, writing a .docx file" do
    allow(Metanorma::Docx).to receive(:convert)
    processor.output("<xml/>", "in.xml", "out.doc", :doc)
    expect(Metanorma::Docx).to have_received(:convert)
      .with("<xml/>", "out.docx")
  end

  it "never writes DOCX content into a .doc file for :docx" do
    allow(Metanorma::Docx).to receive(:convert)
    processor.output("<xml/>", "in.xml", "out.doc", :docx)
    expect(Metanorma::Docx).to have_received(:convert)
      .with("<xml/>", "out.docx")
  end

  it "has no legacy Word converter" do
    expect(defined?(IsoDoc::Itu::WordConvert)).to be_nil
  end

  it "feeds :doc, :docx and the other formats from the presentation XML" do
    expect(%i[docx doc html pdf].map { |e| processor.use_presentation_xml(e) })
      .to all(be true)
  end

  it "does not feed :xml from the presentation XML" do
    expect(processor.use_presentation_xml(:xml)).to be false
  end

  context "when :docx converts real presentation XML" do
    let(:body) do
      input = <<~INPUT
        #{ASCIIDOC_BLANK_HDR}
        == Scope

        This Recommendation covers a sample.

        == Definitions

        === term

        Def.
      INPUT
      semantic = processor.input_to_isodoc(input, nil)
      presxml = IsoDoc::Itu::PresentationXMLConvert.new(presxml_options)
        .convert("test", semantic, true)
      File.write("test.presentation.xml", presxml)
      processor.output(nil, "test.presentation.xml", "test.docx", :docx)
      Zip::File.open("test.docx") { |z| z.read("word/document.xml") }
    end

    it "writes a DOCX zip" do
      body
      expect(File.binread("test.docx", 2)).to eq "PK"
    end

    it "keeps the term definition and body paragraphs" do
      expect(body).to include("Def.", "This Recommendation covers a sample.")
    end
  end

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Itu })
  end

  it "generates IsoDoc XML from a blank document" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
    INPUT
    output = <<~OUTPUT
        #{blank_hdr_gen}
        <sections/>
      </metanorma>
    OUTPUT
    expect(strip_guid(processor.input_to_isodoc(input, nil)))
      .to be_xml_equivalent_to strip_guid(output)
  end
end
