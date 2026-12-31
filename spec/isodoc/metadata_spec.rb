require "spec_helper"
require "fileutils"

logoloc = File.expand_path(
  File.join(File.dirname(__FILE__), "..", "..", "lib", "isodoc", "itu", "html"),
)

RSpec.describe Metanorma::Itu do

  it "localises dates in English" do
    input = <<~INPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu">
      <bibdata>
      <date type="published">2018-09-01</date>
      <date type="published">2018-09</date>
      <date type="published">2018</date>
      <language>en</language>
      </bibdata>
      </itu-standard>
    INPUT
    output = <<~OUTPUT
          <itu-standard xmlns='https://www.calconnect.org/standards/itu' type='presentation'>
        <bibdata>
        <date type='published'>2018-09-01</date>
                 <date type='published' format='ddMMMyyyy'>1.IX.2018</date>
                 <date type='published'>2018-09</date>
                 <date type='published' format='ddMMMyyyy'>IX.2018</date>
                 <date type='published'>2018</date>
                 <date type='published' format='ddMMMyyyy'>2018</date>
                 <language current='true'>en</language>
        </bibdata>
      </itu-standard>
    OUTPUT
    expect(Metanorma::Itu::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
      .gsub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to(output).with_profile(:spec_friendly)
  end

  it "localises dates in Arabic" do
    input = <<~INPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu">
      <bibdata>
      <date type="published">2018-09-01</date>
      <date type="published">2018-09</date>
      <date type="published">2018</date>
      <language>ar</language>
      </bibdata>
      </itu-standard>
    INPUT
    output = <<~OUTPUT
          <itu-standard xmlns='https://www.calconnect.org/standards/itu' type='presentation'>
        <bibdata>
        <date type='published'>2018-09-01</date>
                 <date type='published' format='ddMMMyyyy'>2018.IX.1</date>
                 <date type='published'>2018-09</date>
                 <date type='published' format='ddMMMyyyy'>2018.IX</date>
                 <date type='published'>2018</date>
                 <date type='published' format='ddMMMyyyy'>2018</date>
                 <language current='true'>ar</language>
        </bibdata>
      </itu-standard>
    OUTPUT
    expect(Metanorma::Itu::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
      .gsub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to(output).with_profile(:spec_friendly)
  end

  it "localises dates in Chinese" do
    input = <<~INPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu">
      <bibdata>
      <date type="published">2018-09-01</date>
      <date type="published">2018-09</date>
      <date type="published">2018</date>
      <language>zh</language>
      <script>Hans</script>
      </bibdata>
      </itu-standard>
    INPUT
    output = <<~OUTPUT
          <itu-standard xmlns='https://www.calconnect.org/standards/itu' type='presentation'>
        <bibdata>
          <date type='published'>2018-09-01</date>
                 <date type='published' format='ddMMMyyyy'>2018&#x5E74;9&#x6708;1&#x65E5;</date>
                 <date type='published'>2018-09</date>
                 <date type='published' format='ddMMMyyyy'>2018&#x5E74;9&#x6708;</date>
                 <date type='published'>2018</date>
                 <date type='published' format='ddMMMyyyy'>2018&#x5E74;</date>
      <language current='true'>zh</language>
      <script current='true'>Hans</script>
        </bibdata>
      </itu-standard>
    OUTPUT
    expect(Metanorma::Itu::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
      .gsub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to(output).with_profile(:spec_friendly)
  end
end
