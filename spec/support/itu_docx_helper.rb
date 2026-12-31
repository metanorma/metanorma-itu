require "zip"
require "metanorma/itu/docx/adapter"

# Builds DOCX files from AsciiDoc for the specs of the ITU DOCX output, each
# distinct one once.
module ItuDocxHelper
  NS = {
    "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
    "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math",
    "wp" => "http://schemas.openxmlformats.org/drawingml/2006/" \
            "wordprocessingDrawing",
  }.freeze
  PICTURE = File.expand_path(
    "../../lib/metanorma/itu/presentation/html/" \
    "International_Telecommunication_Union_Logo.png", __dir__
  )
  BREAKS = { "tab" => "\t", "br" => "\n" }.freeze
  BUILT = {} # rubocop:disable Style/MutableConstant

  # The XML parts of the document +body+ of +doctype+, by name. +attributes+
  # are more lines of its header.
  def itu_docx(doctype, body, attributes = "")
    BUILT[[doctype, body, attributes]] ||=
      convert(presentation_xml(doctype, body, attributes))
  end

  def paragraphs(document)
    document.xpath("//w:body//w:p", NS)
  end

  # The paragraph whose text (tabs as "\t") holds +text+.
  def paragraph(document, text)
    paragraphs(document).find { |p| text(p).include?(text) }
  end

  def text(node)
    node.xpath(".//w:t | .//w:tab[parent::w:r] | .//w:br", NS)
      .map { |n| BREAKS.fetch(n.name, n.text) }.join.tr("\u00a0", " ")
  end

  def style_of(paragraph)
    paragraph.at("./w:pPr/w:pStyle", NS)&.[]("w:val")
  end

  def style(docx, id)
    docx["styles"].at("//w:style[@w:styleId='#{id}']", NS)
  end

  # Each tab stop as [alignment, position].
  def tab_stops(node)
    node.xpath(".//w:tabs/w:tab", NS).map { |t| [t["w:val"], t["w:pos"]] }
  end

  private

  def convert(presxml)
    Metanorma::Itu::Docx::Adapter.new.convert(presxml, "helper.docx")
    Zip::File.open("helper.docx") do |zip|
      zip.glob("word/*.xml").to_h do |entry|
        [File.basename(entry.name, ".xml"), Nokogiri::XML(zip.read(entry))]
      end
    end
  end

  def presentation_xml(doctype, body, attributes)
    Metanorma::Registry.instance.register(Metanorma::Itu::Processor)
    semantic = Metanorma::Registry.instance.find_processor(:itu)
      .input_to_isodoc(<<~ADOC, nil)
        = Sample title
        :docnumber: 1000
        :doctype: #{doctype}
        :bureau: T
        :published-date: 2018-10-01
        :copyright-year: 2018
        :language: en
        :novalid:
        :no-isobib:
        #{attributes}
        #{body}
      ADOC
    Metanorma::Itu::Presentation::XMLConvert.new(presxml_options)
      .convert("test", semantic, true)
  end
end
