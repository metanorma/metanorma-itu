# frozen_string_literal: true

# Self-contained: avoids pulling in the gem's full spec_helper (which
# may load unrelated code with pre-existing pubid-* dependency issues).
require "bundler/setup"
require "metanorma/itu/document"
require "metanorma/itu/html"
require "metanorma/html/generator"

# The renderer registration contract: the ITU root and the standoc
# sections it uses must dispatch — an unregistered root renders an
# empty shell (reader chrome with no document body).
RSpec.describe "Metanorma::Itu::Html::Renderer" do
  let(:fixture) do
    Dir[File.expand_path("fixtures/itu/**/*presentation*.xml", __dir__)].first
  end

  it "renders the ITU root to a document body, not an empty shell" do
    skip "no presentation fixture" unless fixture

    model = Metanorma::Itu::Document::Root.from_xml(
      File.read(fixture, encoding: "utf-8"),
    )
    html = Metanorma::Html::Generator.generate(model)
    page = Nokogiri::HTML(html)
    page.css("header, nav, .header-actions, button, kbd").remove

    paragraphs = page.css("p").size
    expect(paragraphs).to be > 5,
                          "document body rendered no content (root dispatch missing)"
    expect(page.at("body").text).to include("ITU-T")
  end

  it "draws the cover publisher mark from the logo records schema" do
    skip "no presentation fixture" unless fixture

    model = Metanorma::Itu::Document::Root.from_xml(
      File.read(fixture, encoding: "utf-8"),
    )
    page = Nokogiri::HTML(Metanorma::Html::Generator.generate(model))

    # The ITU cover mark resolves through the records engine: the theme's
    # `logos` record (ITU x cover x color-light) drawn by the `cover`
    # slot, emitted as a span whose class carries the style value.
    logo = page.at_css(".cover-publishers span.cover-logo")
    expect(logo).not_to be_nil,
                        "cover drew no publisher mark (logo record unresolved)"
    expect(logo["class"]).to eq("cover-logo cover-logo-color-light")
    expect(logo["aria-label"]).to eq("ITU logo")
    expect(logo.at_css("svg")).not_to be_nil, "itu-logo.svg was not inlined"
    expect(logo.at_css("svg")["height"]).to eq("48")
  end

  # ITU presentation XML writes its own middle title at the head of
  # <sections>: the "Recommendation ITU-T ..." line, the resolution title
  # with its place and date and title footnotes, and the "SECTION n"
  # supertitles. They must reach the page, not a title synthesized from
  # bibdata.
  it "renders the middle title paragraphs the presentation XML carries" do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="itu">
        <bibdata type="standard">
          <title language="en" type="main">Invented widget rules</title>
          <docidentifier type="ITU" primary="true">ITU-T Z.999</docidentifier>
        </bibdata>
        <sections>
          <p class="zzSTDTitle1" displayorder="1">Recommendation ITU-T Z.999</p>
          <p class="zzSTDTitle2" displayorder="2">Invented widget rules</p>
          <p class="zzSTDTitle2" displayorder="3"><em>(Atlantis, 2099)</em><fn id="fn1" reference="1"><p id="fnp1">Previously published in Lemuria.</p><fmt-fn-label><sup>1</sup></fmt-fn-label></fn></p>
          <p class="supertitle" displayorder="4">SECTION 1</p>
          <clause id="c1" displayorder="5"><fmt-title depth="1">Scope</fmt-title><p id="p1">Body text.</p></clause>
        </sections>
      </metanorma>
    XML
    model = Metanorma::Itu::Document::Root.from_xml(xml)
    page = Nokogiri::HTML(Metanorma::Html::Generator.generate(model))
    body = page.at_css("main").text.gsub(/\s+/, " ")

    expect(body).to include("Recommendation ITU-T Z.999")
    expect(body).to include("(Atlantis, 2099)")
    expect(body).to include("SECTION 1")
    expect(page.text).to include("Previously published in Lemuria.")
  end

  it "keeps the bibdata title when the title paragraphs are not displayed" do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="itu">
        <bibdata type="standard">
          <title language="en" type="main">Invented widget rules</title>
        </bibdata>
        <sections>
          <p class="zzSTDTitle1">Recommendation ITU-T Z.999</p>
          <clause id="c1" displayorder="1"><fmt-title depth="1">Scope</fmt-title><p id="p1">Body text.</p></clause>
        </sections>
      </metanorma>
    XML
    model = Metanorma::Itu::Document::Root.from_xml(xml)
    page = Nokogiri::HTML(Metanorma::Html::Generator.generate(model))

    expect(page.at_css("main").text).not_to include("Recommendation ITU-T Z.999")
  end

  # The cover reads the Relaton ITU item: the doctype code from the
  # duplicate language-variant <doctype> entries (not the localized
  # display name), the ITU docnumber, and the resolution title lines.
  it "renders the ITU cover doctype, docnumber and resolution title from the Relaton item" do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="itu">
        <bibdata type="standard">
          <title language="en" type="main">Invented widget rules</title>
          <title language="en" type="resolution">Resolution 1</title>
          <title language="en" type="resolution-placedate">(Atlantis, 2099)</title>
          <docnumber>Z.999</docnumber>
          <docidentifier type="ITU" primary="true">ITU-T Z.999</docidentifier>
          <ext>
            <doctype language="en">Recommendation Annex</doctype>
            <doctype language="">recommendation-annex</doctype>
            <flavor>itu</flavor>
          </ext>
        </bibdata>
        <sections>
          <clause id="c1" displayorder="1"><fmt-title depth="1">Scope</fmt-title><p id="p1">Body text.</p></clause>
        </sections>
      </metanorma>
    XML
    model = Metanorma::Itu::Document::Root.from_xml(xml)
    page = Nokogiri::HTML(Metanorma::Html::Generator.generate(model))

    expect(page.at_css(".cover-doctype")&.text&.strip)
      .to eq("Recommendation Annex")
    expect(page.at_css(".cover-meta").text).to include("Z.999")
    expect(page.at_css(".cover-supertitle")&.text&.strip)
      .to eq("Resolution 1")
    expect(page.at_css(".cover-subtitle")&.text&.strip)
      .to eq("(Atlantis, 2099)")
  end

  it "is the renderer the flavor registry resolves" do
    require "metanorma-core"
    entry = Metanorma::Core::Flavors.find(:itu)
    renderer = entry.renderers[:html].call(nil)
    expect(renderer).to eq(Metanorma::Itu::Html::Renderer)
  end
end
