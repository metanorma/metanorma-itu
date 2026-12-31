require "spec_helper"
require "metanorma-core"
require "metanorma/itu/docx/adapter"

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

  context "when routing Word output" do
    let(:adapter) { instance_double(Metanorma::Itu::Docx::Adapter, convert: nil) }

    before do
      allow(Metanorma::Itu::Docx::Adapter).to receive(:new).and_return(adapter)
    end

    it "routes :docx to the ITU DOCX adapter" do
      processor.output("<xml/>", "in.xml", "out.docx", :docx)
      expect(adapter).to have_received(:convert).with("<xml/>", "out.docx")
    end

    it "routes :doc to the ITU DOCX adapter, writing a .docx file" do
      processor.output("<xml/>", "in.xml", "out.doc", :doc)
      expect(adapter).to have_received(:convert).with("<xml/>", "out.docx")
    end

    it "never writes DOCX content into a .doc file for :docx" do
      processor.output("<xml/>", "in.xml", "out.doc", :docx)
      expect(adapter).to have_received(:convert).with("<xml/>", "out.docx")
    end
  end

  context "when :doc and :docx, one file, are written at once" do
    let(:running) { [] }

    before do
      adapter = instance_double(Metanorma::Itu::Docx::Adapter)
      allow(Metanorma::Itu::Docx::Adapter).to receive(:new).and_return(adapter)
      allow(adapter).to receive(:convert) do
        running << :start
        sleep 0.05
        running << :end
      end
    end

    it "writes one after the other" do
      %i[doc docx].map do |format|
        Thread.new { processor.output("<xml/>", "in.xml", "out.doc", format) }
      end.each(&:join)
      expect(running).to eq %i[start end start end]
    end
  end

  # Word output goes through the ITU DOCX adapter, built on
  # metanorma-iso's isodoc/iso/docx, which 3.4.x does not have.
  context "with the metanorma-iso the gemspec admits" do
    let(:requirement) do
      gemspec = Gem::Specification.load(
        File.expand_path("../../metanorma-itu.gemspec", __dir__),
      )
      gemspec.dependencies.find { |d| d.name == "metanorma-iso" }.requirement
    end

    def admits?(version)
      requirement.satisfied_by?(Gem::Version.new(version))
    end

    it "admits no metanorma-iso older than 3.5.74" do
      expect(%w[3.4.2 3.4.10 3.5.73 3.5.74].map { |v| admits?(v) })
        .to eq [false, false, false, true]
    end

    it "is met by the loaded metanorma-iso, which has the ISO DOCX adapter" do
      expect([admits?(Gem.loaded_specs["metanorma-iso"].version.to_s),
              $LOAD_PATH.resolve_feature_path("metanorma/iso/docx/adapter")
                &.first])
        .to eq [true, :rb]
    end
  end

  it "has no legacy Word converter" do
    expect(defined?(Metanorma::Itu::Presentation::WordConvert)).to be_nil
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
      presxml = Metanorma::Itu::Presentation::XMLConvert.new(presxml_options)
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

    it "writes :doc asked for as test.doc into test.docx" do
      body
      FileUtils.rm_f("test.docx")
      processor.output(nil, "test.presentation.xml", "test.doc", :doc)
      expect([File.exist?("test.doc"), File.binread("test.docx", 2)])
        .to eq [false, "PK"]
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
