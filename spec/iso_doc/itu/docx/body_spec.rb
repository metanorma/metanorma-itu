require "spec_helper"
require_relative "../../../support/itu_docx_helper"

# The blocks of the body of ITU DOCX output, as in ITU's published Word
# files (metanorma/metanorma#1930).
RSpec.describe Metanorma::Itu::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  include ItuDocxHelper

  let(:ns) { ItuDocxHelper::NS }
  let(:docx) { itu_docx("recommendation", body, ":status: in-force") }
  let(:document) { docx["document"] }
  let(:body) do
    <<~ADOC

      == Scope

      NOTE: A plain note.

      Firstfootnote:[The same note.] and againfootnote:[The same note.].

      .Named example
      [example]
      An example.

      A line +
      and another.

      A line with nothing after it. +

      .A figure
      [width=200,height=100]
      image::#{ItuDocxHelper::PICTURE}[]

      [[eq]]
      [stem]
      ++++
      x = 1
      ++++

      [bibliography]
      == References

      * [[[ref1,ITU-T A.5]]], _Generic procedures_

      == Definitions

      === Terms defined elsewhere

      ==== amendment

      A change to a text.

      [.source]
      <<ref1>>

      ==== plain term

      Without a source.

      == Abbreviations

      CD:: Compact Disk
      DVD:: Digital Versatile Disk
    ADOC
  end

  # The labels of a list of +size+ items, filled in.
  def labels(type, size)
    item = "<li><fmt-name><semx element=\"autonum\" source=\"a\"/>" \
           "<span>)</span></fmt-name></li>"
    xml = Metanorma::Itu::Docx::ListLabels
      .fill("<ol type=\"#{type}\">#{item * size}</ol>")
    Nokogiri::XML(xml).xpath("//fmt-name").map(&:text)
  end

  it "sets a term, its source and its definition in one paragraph" do
    expect(text(paragraph(document, "A change to a text.")))
      .to match(/\A3\.1\.1\.\tamendment \[ITU.T A\.5\]: A change to a text\.\z/)
  end

  it "sets a term without a source in one paragraph" do
    expect(text(paragraph(document, "Without a source.")))
      .to eq "3.1.2.\tplain term: Without a source."
  end

  it "sets the number of a term in bold" do
    run = paragraph(document, "A change to a text.").at("./w:r[w:t]", ns)
    expect(run.at("./w:rPr/w:b", ns)).not_to be_nil
  end

  it "sets a reference apart from its tag" do
    expect(text(paragraph(document, "Generic procedures")))
      .to match(/\A\[ITU.T A\.5\]\t.*Generic procedures/)
  end

  it "sets abbreviations in two columns, a fifth and the rest of the width" do
    columns = paragraph(document, "Compact Disk")
      .xpath("ancestor::w:tbl/w:tblGrid/w:gridCol/@w:w", ns)
      .map { |w| w.value.to_i }
    expect([columns.size, (columns.first * 100.0 / columns.sum).round])
      .to eq [2, 20]
  end

  it "sizes a picture in pixels" do
    extent = document.xpath("//w:body/w:p//wp:inline/wp:extent", ns)
      .map { |e| [e["cx"], e["cy"]] }
    expect(extent).to include([(200 * 9525).to_s, (100 * 9525).to_s])
  end

  it "sets an equation at the centre tab stop and its number at the right" do
    equation = paragraphs(document).find { |p| style_of(p) == "Formula" }
    content = equation.xpath("./w:r | ./m:oMath | ./m:oMathPara", ns)
      .map { |n| n.name == "r" ? text(n) : n.name }
    expect(content).to eq ["\t", "\t", "oMath", "\t", "(1-1)"]
  end

  it "points a second reference to a footnote back to the first" do
    twice = paragraph(document, "and again")
    fields = twice.xpath(".//w:instrText", ns).map { |f| f.text.strip }
    names = twice.xpath("./w:bookmarkStart/@w:name", ns).map(&:value)
    expect([twice.xpath(".//w:footnoteReference", ns).size, fields])
      .to eq [1, ["NOTEREF #{names.grep(/Footnote/).first} \\h"]]
  end

  it "follows the label of a note with a space" do
    expect(text(paragraph(document, "A plain note.")))
      .to match(/\ANOTE – A plain note\.\z/)
  end

  it "gives the title of an example a line of its own" do
    expect(paragraphs(document).map { |p| text(p) })
      .to include(a_string_matching(/\AEXAMPLE\W+Named example\z/),
                  "An example.")
  end

  # Presentation XML has such labels in some lists of notes (G.650.1).
  it "numbers a list whose labels come without their number" do
    expect([labels("alphabet", 2), labels("arabic", 2), labels("roman", 4)])
      .to eq [%w[a) b)], %w[1) 2)], %w[i) ii) iii) iv)]]
  end

  it "does not stretch a line that ends in a line break" do
    line = paragraph(document, "and another.")
    expect([line.at("./w:pPr/w:jc", ns)["w:val"], text(line)])
      .to eq ["left", "A line\nand another."]
  end

  it "drops a line break that ends a paragraph" do
    expect(text(paragraph(document, "A line with nothing")))
      .to eq "A line with nothing after it."
  end

  context "with a table" do
    let(:body) do
      <<~ADOC

        == Scope

        [%header,cols="<,<,^"]
        |===
        |Family |Specification |Published

        |One |#{'A long summary of the first specification. ' * 3} |2018
        |===

        |===
        |Editor |E-mail: mailto:first.editor.of.many@example.com[]
        |===
      ADOC
    end
    let(:rows) { document.xpath("//w:tbl[.//w:t='Published']/w:tr", ns) }

    it "repeats the header row on each page, in bold" do
      header = rows.map { |r| r.xpath("./w:trPr/w:tblHeader", ns).size }
      name = style_of(paragraph(rows.first, "Published"))
      expect([header, style(docx, name).xpath(".//w:b", ns).size])
        .to eq [[1, 0], 1]
    end

    it "centres the header and aligns the cells as the source does" do
      expect(rows.map { |r| r.xpath(".//w:jc/@w:val", ns).map(&:value) })
        .to eq [%w[center center center], %w[left left center]]
    end

    it "counts the text of links in the width of a column" do
      width = document.at("//w:tc[.//w:t[contains(., 'example.com')]]" \
                          "/w:tcPr/w:tcW/@w:w", ns)
      expect(width.value.to_i).to be > 3000
    end

    it "leaves room for the longest word of a column" do
      widths = rows.first.xpath("../w:tblGrid/w:gridCol/@w:w", ns)
        .map { |w| w.value.to_i }
      expect([widths.last >= 1200, widths.sum]).to eq [true, 9639]
    end
  end

  context "with a resolution" do
    let(:docx) do
      itu_docx("resolution", <<~ADOC, ":status: in-force")

        == First

        Text.

        == Second

        Text.

        [appendix]
        == Forms

        Text.
      ADOC
    end

    it "writes each section label once" do
      labels = paragraphs(document).map { |p| text(p) }.grep(/\ASECTION \d/)
      expect(labels).to eq ["SECTION 1", "SECTION 2"]
    end

    it "centres the section labels" do
      label = paragraph(document, "SECTION 2")
      expect(style(docx, style_of(label)).at(".//w:jc", ns)["w:val"])
        .to eq "center"
    end

    it "sets the label of an annex above its title, on the same page" do
      title = paragraph(document, "Forms")
      expect([text(title.previous_element),
              title.at("./w:pPr/w:pageBreakBefore/@w:val", ns)&.value])
        .to match [/\AANNEX/i, /\A(false|0)\z/]
    end
  end
end
