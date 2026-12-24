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
    expect(processor.output_formats.sort).to eq [[:doc, "doc"], [:docx, "docx"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
  end

  it "routes :docx to Metanorma::Docx" do
    allow(Metanorma::Docx).to receive(:convert)
    processor.output("<xml/>", "in.xml", "out.docx", :docx)
    expect(Metanorma::Docx).to have_received(:convert)
      .with("<xml/>", "out.docx")
  end

  it "never builds the legacy WordConvert for :docx" do
    allow(Metanorma::Docx).to receive(:convert)
    allow(IsoDoc::Itu::WordConvert).to receive(:new)
    processor.output("<xml/>", "in.xml", "out.docx", :docx)
    expect(IsoDoc::Itu::WordConvert).not_to have_received(:new)
  end

  it "feeds :docx and the legacy formats from the presentation XML" do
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

  it "keeps :doc on the legacy WordConvert" do
    legacy = instance_double(IsoDoc::Itu::WordConvert, convert: nil)
    allow(IsoDoc::Itu::WordConvert).to receive(:new).and_return(legacy)
    allow(Metanorma::Docx).to receive(:convert)
    processor.output("<xml/>", "in.xml", "out.doc", :doc)
    expect(legacy).to have_received(:convert)
  end

  it "does not send :doc to Metanorma::Docx" do
    legacy = instance_double(IsoDoc::Itu::WordConvert, convert: nil)
    allow(IsoDoc::Itu::WordConvert).to receive(:new).and_return(legacy)
    allow(Metanorma::Docx).to receive(:convert)
    processor.output("<xml/>", "in.xml", "out.doc", :doc)
    expect(Metanorma::Docx).not_to have_received(:convert)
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
