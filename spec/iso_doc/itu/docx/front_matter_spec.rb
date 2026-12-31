require "spec_helper"
require_relative "../../../support/itu_docx_helper"

# The pages before the body of ITU DOCX output, and what repeats on each
# page, as in ITU's published Word files (metanorma/metanorma#1930).
RSpec.describe Metanorma::Itu::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  include ItuDocxHelper

  let(:ns) { ItuDocxHelper::NS }
  let(:docx) { itu_docx("recommendation", body, ":status: in-force") }
  let(:document) { docx["document"] }
  let(:body) do
    <<~ADOC

      [abstract]
      == Summary

      This is the summary.

      == First clause

      === Second level

      ==== Third level

      Text.

      [appendix]
      == The annex

      === Clause of the annex

      Text.
    ADOC
  end

  # Where the first paragraph with each of +words+ stands.
  def order(*words)
    all = paragraphs(document).map { |p| text(p) }
    words.map { |word| all.index { |t| t.include?(word) } }
  end

  context "with the title page" do
    it "leaves no stray text in the properties of the table cells" do
      expect(document.xpath("//w:tcPr/text()", ns).map(&:text)
        .reject { |t| t.strip.empty? }).to be_empty
    end

    it "places the red band on the page, behind the text" do
      anchor = document.at("//wp:anchor", ns)
      expect([anchor["behindDoc"],
              anchor.at("./wp:positionH", ns)["relativeFrom"]])
        .to eq %w[1 page]
    end

    it "gives the red band every side of its effect extent" do
      extent = document.at("//wp:anchor/wp:effectExtent", ns)
      expect(%w[l t r b].map { |side| extent[side] }).to eq %w[0 0 0 0]
    end

    it "has the ITU logo" do
      expect(document.xpath("//w:body/w:p[w:pPr/w:sectPr][1]" \
                            "/preceding-sibling::*//wp:inline", ns).size)
        .to eq 1
    end

    it "spaces the letters of the organisation's name" do
      name = paragraph(document, "International Telecommunication Union")
      expect(name.at(".//w:rPr/w:spacing", ns)["w:val"].to_i).to be > 0
    end
  end

  context "with an unpublished recommendation" do
    let(:docx) do
      itu_docx("recommendation", body, ":status: draft\n:draft: 1.0")
    end

    it "shows the warning once, in the box of the title page" do
      warnings = paragraphs(document)
        .select { |p| text(p).start_with?("CAUTION!") }
      expect(warnings.map { |p| p.xpath("ancestor::w:tbl", ns).size }).to eq [1]
    end
  end

  context "with the intro page and the boilerplate" do
    it "orders them as the published files do" do
      at = order("Summary", "FOREWORD", "INTELLECTUAL PROPERTY RIGHTS",
                 "© ITU 2018", "Table of Contents", "First clause")
      expect(at).to eq at.compact.sort
    end

    it "centres the copyright line" do
      line = paragraph(document, "© ITU 2018")
      expect(style(docx, style_of(line)).at(".//w:jc", ns)["w:val"])
        .to eq "center"
    end
  end

  context "with the table of contents" do
    def entries
      paragraphs(document).select { |p| style_of(p).to_s.start_with?("TOC") }
        .map { |p| [style_of(p), text(p)] }
    end

    it "lists two levels, those of the annexes included" do
      expect(entries.last(4)).to match(
        [["TOC1", "6.\tFirst clause\t1"], ["TOC2", "6.1.\tSecond level\t1"],
         ["TOC1", a_string_matching(/\AAnnex A.*The annex\t1\z/)],
         ["TOC2", "A.1.\tClause of the annex\t1"]],
      )
    end

    it "heads the page numbers at the right margin" do
      heading = paragraphs(document).find { |p| text(p) == "\tPage" }
      expect(tab_stops(heading).last).to eq %w[right 9639]
    end
  end

  context "with the running footers" do
    it "keeps the page number on the outer side of the page" do
      name = "Rec. ITU-T 1000-E (10/2018)"
      expect(%w[footer1 footer2].map { |part| text(docx[part]).strip })
        .to match [/\A1\t+#{Regexp.escape(name)}\z/,
                   /\A#{Regexp.escape(name)}\t+1\z/]
    end

    it "sets the footers apart for even and odd pages" do
      expect(docx["settings"].at("//w:evenAndOddHeaders", ns)).not_to be_nil
    end

    it "clears the tab stops of Normal, which are not the footer's" do
      expect(tab_stops(style(docx, "FooterQP")))
        .to include(%w[clear 794], %w[clear 1985], %w[right 9639])
    end
  end

  it "gives every style a name of its own" do
    names = docx["styles"].xpath("//w:style/w:name/@w:val", ns).map(&:value)
    expect(names).to eq names.uniq
  end
end
