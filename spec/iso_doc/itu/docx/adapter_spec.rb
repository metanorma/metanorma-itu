require "spec_helper"
require "zip"
require "isodoc/itu/docx/adapter"

# ITU DOCX output (metanorma/metanorma#1930): the ISO adapter, laid out and
# styled from the legacy ITU Word assets in lib/isodoc/itu/html.
RSpec.describe IsoDoc::Itu::Docx::Adapter do
  def ns
    { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }
  end

  def processor
    Metanorma::Registry.instance.register(Metanorma::Itu::Processor)
    Metanorma::Registry.instance.find_processor(:itu)
  end

  def adoc(doctype)
    <<~ADOC
      = Sample title
      :docnumber: 1000
      :doctype: #{doctype}
      :status: in-force
      :bureau: T
      :group: Study Group 17
      :study-group-period: 2017-2020
      :published-date: 2018-10-01
      :language: en
      :novalid:
      :no-isobib:

      == Scope

      This Recommendation covers a sample.

      * first item
      * second item

      NOTE: A note.
    ADOC
  end

  # The named parts of the DOCX written for a document of +doctype+.
  def parts(doctype)
    semantic = processor.input_to_isodoc(adoc(doctype), nil)
    presxml = IsoDoc::Itu::PresentationXMLConvert.new(presxml_options)
      .convert("test", semantic, true)
    described_class.new.convert(presxml, "test.docx")
    Zip::File.open("test.docx") do |zip|
      %w[document styles numbering footer1].to_h do |name|
        [name, Nokogiri::XML(zip.read("word/#{name}.xml"))]
      end
    end
  end

  def texts(node)
    node.xpath(".//w:t", ns).map(&:text).join
  end

  def style(styles, id)
    styles.at("//w:style[@w:styleId='#{id}']", ns)
  end

  def attributes(node, names)
    names.map { |name| node["w:#{name}"] }
  end

  def first_level(numbering, list)
    numbering.at("//w:abstractNum[@w:abstractNumId='#{list}']" \
                 "/w:lvl[@w:ilvl='0']", ns)
  end

  # The format and text of the first level of +list+.
  def label(numbering, list)
    level = first_level(numbering, list)
    [level.at("./w:numFmt", ns)["w:val"], level.at("./w:lvlText", ns)["w:val"]]
  end

  # The text before the first section break.
  def cover_text(document)
    cover = document.xpath("//w:body/*").take_while do |node|
      node.at("./w:pPr/w:sectPr", ns).nil?
    end
    cover.map { |node| texts(node) }.join(" ")
  end

  context "with a recommendation" do
    let(:docx) { parts("recommendation") }
    let(:body) do
      paragraphs = document.xpath("//w:body/w:p", ns).map do |p|
        [p.at("./w:pPr/w:pStyle", ns)&.[]("w:val"), texts(p),
         p.at("./w:pPr/w:numPr/w:numId", ns)&.[]("w:val")]
      end
      paragraphs.drop_while { |id, _| id != "zzSTDTitle1" }
    end

    def document
      docx["document"]
    end

    def styles
      docx["styles"]
    end

    def sections
      document.xpath("//w:sectPr", ns)
    end

    it "writes a DOCX package" do
      docx
      expect(File.binread("test.docx", 2)).to eq "PK"
    end

    it "sets every page to the size of the @page rules" do
      sizes = sections.map { |s| attributes(s.at("./w:pgSz", ns), %w[w h]) }
      expect(sizes.uniq).to eq [%w[11907 16840]]
    end

    it "gives the cover, front matter and body the @page margins" do
      sides = %w[top right bottom left header footer]
      margins = sections.map { |s| attributes(s.at("./w:pgMar", ns), sides) }
      expect(margins).to eq [%w[1089 1089 284 1089 567 284],
                             %w[1089 1089 1089 1089 482 482],
                             %w[1134 1134 1134 1134 567 567]]
    end

    it "sets Normal as the legacy stylesheet does" do
      normal = style(styles, "Normal")
      expect([normal.at(".//w:rFonts", ns)["w:ascii"],
              normal.at(".//w:sz", ns)["w:val"],
              normal.at(".//w:jc", ns)["w:val"]])
        .to eq ["Times New Roman", "24", "both"]
    end

    it "sets notes in the smaller font size" do
      expect(style(styles, "Note").at(".//w:sz", ns)["w:val"]).to eq "22"
    end

    it "indents enumlev1 as the legacy stylesheet does" do
      indent = style(styles, "enumlev1").at(".//w:ind", ns)
      expect(attributes(indent, %w[left hanging])).to eq %w[794 794]
    end

    it "leaves the clause headings of a recommendation uncentred" do
      expect(style(styles, "Heading1").at(".//w:jc", ns)).to be_nil
    end

    it "bullets list l3 with an en dash" do
      expect(label(docx["numbering"], 3)).to eq ["bullet", "–"]
    end

    it "letters list l2 as a), b), c)" do
      expect(label(docx["numbering"], 2)).to eq ["lowerLetter", "%1)"]
    end

    it "puts the title page before the first section break" do
      expect(cover_text(document))
        .to include("International Telecommunication Union", "ITU-T",
                    "1000", "Sample title", "(10/2018)")
    end

    it "opens the body with the title lines" do
      expect(body.first(2).map(&:first)).to eq %w[zzSTDTitle1 zzSTDTitle2]
    end

    it "styles the body as the legacy Word output" do
      expect(body).to include(["Heading1", "1.Scope", nil],
                              ["enumlev1", "first item", "4"],
                              ["Note", a_string_matching(/\ANOTE\W+A note/),
                               nil])
    end

    it "writes the legacy running footer" do
      expect(texts(docx["footer1"].root)).to eq "Rec. ITU-T 1000-E (10/2018)"
    end

    it "numbers the footer pages with a field" do
      expect(docx["footer1"].at("//w:instrText", ns).text.strip).to eq "PAGE"
    end
  end

  context "with a resolution" do
    it "centres its clause headings, as the legacy stylesheet does" do
      heading = style(parts("resolution")["styles"], "Heading1")
      expect(heading.at(".//w:jc", ns)["w:val"]).to eq "center"
    end
  end

  context "with a contribution" do
    it "has no title page" do
      document = parts("contribution")["document"]
      expect(document.xpath("//w:sectPr", ns).size).to eq 2
    end
  end
end
