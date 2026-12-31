# frozen_string_literal: true

# Self-contained: avoids pulling in the gem's full spec_helper (which
# may load unrelated code with pre-existing pubid-* dependency issues).
require "bundler/setup"
require "metanorma/itu/document"

# The Relaton ITU item is the document's bibliographic record. A
# serialized ITU document may carry the doctype code and a localized
# display name as separate <doctype> entries; the reader picks the code.
RSpec.describe Metanorma::Itu::Document::Doctype do
  def bibdata(xml)
    Relaton::Itu::Bibdata.from_xml(xml)
  end

  it "reads the code entry beside the localized display form" do
    item = bibdata(<<~XML)
      <bibdata type="standard">
        <ext>
          <doctype language="">recommendation</doctype>
          <doctype language="en">Recommendation</doctype>
          <flavor>itu</flavor>
        </ext>
      </bibdata>
    XML

    expect(described_class.code(item)).to eq("recommendation")
  end

  it "reads the ITU code whatever the entry order" do
    item = bibdata(<<~XML)
      <bibdata type="standard">
        <ext>
          <doctype language="en">Recommendation Annex</doctype>
          <doctype language="">recommendation-annex</doctype>
          <flavor>itu</flavor>
        </ext>
      </bibdata>
    XML

    expect(described_class.code(item)).to eq("recommendation-annex")
  end

  it "reads a single semantic doctype" do
    item = bibdata(<<~XML)
      <bibdata type="standard">
        <ext>
          <doctype>service-publication</doctype>
          <flavor>itu</flavor>
        </ext>
      </bibdata>
    XML

    expect(described_class.code(item)).to eq("service-publication")
  end

  it "returns nil without a doctype" do
    expect(described_class.code(bibdata('<bibdata type="standard"/>')))
      .to be_nil
    expect(described_class.code(Relaton::Itu::ItemData.new)).to be_nil
  end

  describe "Metanorma::Itu::Document::Root" do
    let(:fixture) do
      File.expand_path(
        "../../../fixtures/itu/T-REC-J.1108-201901-P-draft/en.presentation.xml",
        __dir__,
      )
    end

    it "carries the duplicate language-variant doctypes on the Relaton item" do
      root = Metanorma::Itu::Document::Root.from_xml(
        File.read(fixture, encoding: "utf-8"),
      )

      expect(root.bibdata).to be_a(Relaton::Itu::ItemData)
      expect(root.bibdata.ext.doctype.map(&:content))
        .to eq(["recommendation", "Recommendation"])
      expect(described_class.code(root.bibdata)).to eq("recommendation")
    end
  end
end
