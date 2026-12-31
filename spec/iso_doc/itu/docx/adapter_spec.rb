require "spec_helper"
require "open3"
require "zip"
require "metanorma/itu/docx/adapter"

# ITU DOCX output (metanorma/metanorma#1930): the ISO adapter, laid out and
# styled from the legacy ITU Word assets in lib/isodoc/itu/html.
RSpec.describe Metanorma::Itu::Docx::Adapter do
  def ns
    { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }
  end

  def processor
    Metanorma::Registry.instance.register(Metanorma::Itu::Processor)
    Metanorma::Registry.instance.find_processor(:itu)
  end

  def adoc(doctype, extra = "")
    <<~ADOC + extra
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
  # A given block may edit the Presentation XML (a Nokogiri document)
  # before conversion.
  def parts(doctype, extra = "", &edit)
    presxml = presentation_xml(doctype, extra)
    presxml = edited(presxml, &edit) if edit
    described_class.new.convert(presxml, "test.docx")
    Zip::File.open("test.docx") do |zip|
      %w[document styles numbering header2 footer1 footer2].to_h do |name|
        [name, Nokogiri::XML(zip.read("word/#{name}.xml"))]
      end
    end
  end

  def presentation_xml(doctype, extra)
    semantic = processor.input_to_isodoc(adoc(doctype, extra), nil)
    Metanorma::Itu::Presentation::XMLConvert.new(presxml_options)
      .convert("test", semantic, true)
  end

  def edited(presxml)
    xml = Nokogiri::XML(presxml)
    yield xml
    xml.to_xml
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
      expect(%w[footer1 footer2].map { |f| texts(docx[f].root) })
        .to eq ["1Rec. ITU-T 1000-E (10/2018)", "Rec. ITU-T 1000-E (10/2018)1"]
    end

    it "numbers the footer pages with a field" do
      expect(%w[footer1 footer2]
        .map { |f| docx[f].at("//w:instrText", ns).text.strip })
        .to eq %w[PAGE PAGE]
    end
  end

  context "with a summary, an uncaptioned table and pseudocode" do
    def body
      <<~ADOC

        [[tab1]]
        |===
        |A |B

        a|
        [[cellnote]]
        NOTE: A cell note.
        |C
        |===

        [pseudocode,id=pc1]
        ====
        first pseudocode line

        second pseudocode line

        . pseudocode step

        third pseudocode line

        [[pcnote]]
        [NOTE]
        --
        A pseudocode note.

        * listed in a note
        --
        ====

        A domain named [smallcap]#_agent_# here.

        Struck: [strike]#see <<tab1>>#.

        [abstract]
        == Summary

        This is the summary.

        [preface]
        == Acknowledgements

        Thanks to all contributors.
      ADOC
    end

    # Standoc writes this preface section as a clause; the ITU samples
    # (T-FG-AI4H-2022-MSW) carry it as <acknowledgements>, which the
    # adapter must write.
    let(:document) do
      parts("recommendation", body) do |xml|
        xml.at("//*[local-name()='preface']/*[local-name()='clause']" \
               "[*[local-name()='title'] = 'Acknowledgements']")
          .name = "acknowledgements"
      end["document"]
    end

    def bookmarks
      document.xpath("//w:bookmarkStart/@w:name", ns).map(&:value)
    end

    def paragraph_texts
      document.xpath("//w:body/w:p", ns).map { |p| texts(p) }
    end

    it "gives the preface clause its title" do
      titles = document.xpath("//w:p[w:pPr/w:pStyle/@w:val='h1Preface']", ns)
      expect(titles.map { |p| texts(p) }).to include("Summary")
    end

    it "bookmarks a table without a caption" do
      expect(bookmarks).to include("tab1")
    end

    it "bookmarks a note in a table cell on its paragraph" do
      note = document.at("//w:tc/w:p[w:bookmarkStart/@w:name='cellnote']", ns)
      expect(texts(note)).to match(/NOTE\W+A cell note/)
    end

    it "writes the paragraphs of a pseudocode figure" do
      expect(paragraph_texts).to include("first pseudocode line",
                                         "second pseudocode line")
    end

    it "keeps the paragraphs and lists of a pseudocode figure in order" do
      at = ["second pseudocode line", "pseudocode step",
            "third pseudocode line"].map do |line|
        paragraph_texts.index { |text| text.include?(line) }
      end
      expect(at.compact.sort).to eq at
    end

    it "writes the acknowledgements, which the ISO preface model drops" do
      titles = document.xpath("//w:p[w:pPr/w:pStyle/@w:val='h1Preface']", ns)
      expect([titles.map { |p| texts(p) }, paragraph_texts])
        .to match([include("Acknowledgements"),
                   include("Thanks to all contributors.")])
    end

    it "keeps a reference inside struck-through text" do
      struck = document.xpath("//w:r[w:rPr/w:strike]", ns).map { |r| texts(r) }
      expect(struck.join).to match(/see\s*Table/)
    end

    it "keeps italic words in small capitals" do
      run = document.xpath("//w:r[w:rPr/w:smallCaps]", ns)
        .find { |r| texts(r) == "agent" }
      expect(run.at("./w:rPr/w:i", ns)).not_to be_nil
    end

    it "writes a list inside a figure note" do
      item = document.xpath("//w:body/w:p", ns)
        .find { |p| texts(p) == "listed in a note" }
      expect(item.at("./w:pPr/w:pStyle", ns)["w:val"]).to eq "enumlev1"
    end

    it "bookmarks the note of a pseudocode figure" do
      expect(bookmarks).to include("pc1", "pcnote")
    end
  end

  context "with a resolution" do
    it "centres its clause headings, as the legacy stylesheet does" do
      heading = style(parts("resolution")["styles"], "Heading1")
      expect(heading.at(".//w:jc", ns)["w:val"]).to eq "center"
    end
  end

  context "with a contribution" do
    let(:docx) { parts("contribution") }

    it "is one section, without a title page" do
      expect(docx["document"].xpath("//w:sectPr", ns).size).to eq 1
    end

    # The legacy header puts the document number in a no-proof span, as
    # it does the cached page number "2"; only the page number goes.
    it "keeps the document number in the running header" do
      words = texts(docx["header2"].root).split
      expect(words).to include(a_string_including("1000"))
        .and(satisfy { |w| !w.include?("2") })
    end
  end

  # metanorma deletes IsoDoc::WordConvert (metanorma#2134); metanorma-iso
  # still subclasses it, so the adapter must not load ISO's Word converter.
  context "without IsoDoc::WordConvert" do
    def lib
      File.expand_path("../../../../lib", __dir__)
    end

    # Runs +code+ in a Ruby where no isodoc/word_convert.rb can load.
    def without_word_convert(code)
      script = <<~RUBY
        $LOAD_PATH.each do |dir|
          path = File.join(dir, "isodoc/word_convert.rb")
          $LOADED_FEATURES << path if File.exist?(path)
        end
        #{code}
      RUBY
      gemfile = ENV.fetch("BUNDLE_GEMFILE") do
        File.expand_path("../../../../Gemfile", __dir__)
      end
      Open3.capture2e({ "BUNDLE_GEMFILE" => gemfile }, RbConfig.ruby,
                      "-rbundler/setup", "-I", lib, "-e", script)
    end

    def convert_in_subprocess
      File.write("test.presentation.xml",
                 presentation_xml("recommendation", ""))
      out, = without_word_convert(<<~RUBY)
        require "metanorma-itu"
        require "metanorma/itu/docx/adapter"
        Metanorma::Itu::Docx::Adapter.new
          .convert("test.presentation.xml", "test.docx")
        puts "word_convert=\#{!!defined?(IsoDoc::WordConvert)}"
        puts "package=\#{File.binread("test.docx", 2)}"
      RUBY
      out.lines.map(&:chomp)
    end

    it "loads the adapter and writes a DOCX" do
      expect(convert_in_subprocess)
        .to include("word_convert=false", "package=PK")
    end
  end
end
