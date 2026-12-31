require "spec_helper"

RSpec.describe Metanorma::Itu do
  # mathml1 feeds the flavor's number symbols into isodoc's Plurimath
  # formatter through the plurimath 0.12 symbols= writer; the legacy
  # localizer_symbols= name raises NoMethodError on 0.12 (plurimath#640).
  it "localises MathML numbers through the flavor number symbols" do
    input = <<~INPUT
      <itu-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata>
          <title language="en">test</title>
          <language>en</language>
        </bibdata>
        <preface>
          <p>
            <stem type="MathML">
              <math xmlns="http://www.w3.org/1998/Math/MathML">
                <mn>3000000</mn>
              </math>
            </stem>
          </p>
        </preface>
      </itu-standard>
    INPUT

    presxml = Metanorma::Itu::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    fmt_stems = Nokogiri::XML(presxml)
      .xpath("//*[local-name() = 'fmt-stem']//*[local-name() = 'semx']")
      .map { |semx| semx.text.strip }
    expect(fmt_stems).to include("3'000'000")
  end
end
