require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Itu do
  it "processes amendments and corrigenda" do
    input = <<~INPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu">
      <bibdata>
      <language>en</language>
      <script>Latn</script>
      <ext>
      <structuredidentifier>
              <amendment>1</amendment>
              <corrigendum>2</corrigendum>
      </structuredidentifier>
      </ext>
      </bibdata>
      </itu-standard>
    INPUT
    output = <<~OUTPUT
          <itu-standard xmlns='https://www.calconnect.org/standards/itu' type='presentation'>
        <bibdata>
          <language current="true">en</language>
          <script current="true">Latn</script>
          <ext>
            <structuredidentifier>
      <amendment language=''>1</amendment>
      <amendment language='en'>Amendment 1</amendment>
      <corrigendum language=''>2</corrigendum>
      <corrigendum language='en'>Corrigendum 2</corrigendum>
            </structuredidentifier>
          </ext>
        </bibdata>
      </itu-standard>
    OUTPUT
    expect(strip_guid(Metanorma::Itu::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
      .gsub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to output
  end

  it "processes titles for service publications" do
    input = <<~INPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu">
      <bibdata>
      <language>en</language>
      <script>Latn</script>
      <title type="main">Title</title>
      <date type="published">2010-09-08</date>
      <ext>
      <doctype>service-publication</doctype>
      </ext>
      </bibdata>
      </itu-standard>
    INPUT
    output = <<~OUTPUT
          <itu-standard xmlns='https://www.calconnect.org/standards/itu' type='presentation'>
        <bibdata>
          <language current='true'>en</language>
                 <script current='true'>Latn</script>
                 <title type='main'>Title</title>
                 <title language='en' format='text/plain' type='position-sp'>(Position on 8 September 2010)</title>
                 <date type='published'>2010-09-08</date>
                 <date type='published' format='ddMMMyyyy'>8.IX.2010</date>
                 <ext>
                   <doctype language=''>service-publication</doctype>
                   <doctype language='en'>Service Publication</doctype>
                 </ext>
        </bibdata>
      </itu-standard>
    OUTPUT
    expect(strip_guid(Metanorma::Itu::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
      .gsub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to output
  end

  it "processes titles for resolutions" do
    input = <<~INPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu">
      <bibdata>
      <docnumber>1</docnumber>
      <edition>1</edition>
      <language>en</language>
      <script>Latn</script>
      <title type="main">Title</title>
      <date type="published">2010-09-08</date>
      <ext>
      <doctype>resolution</doctype>
      <meeting>World Meeting on Stuff</meeting>
      <meeting-place>Andorra</meeting-place>
      <meeting-date><from>1204-04-01</from><to>1207-01-01</to></meeting-date>
      </ext>
      </bibdata>
      <sections>
      <clause id="A">
      <note type="title-footnote" id="A1"><p>One fn</p></note>
      <note type="title-footnote" id="A2"><p>Another fn</p></note>
      <p>Hello.<fn reference="3"><p>Normal footnote</p></fn></p>
      </clause>
      </sections>
      </itu-standard>
    INPUT
    presxml = <<~OUTPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu" type="presentation">
         <bibdata>
            <docnumber>1</docnumber>
            <edition language="">1</edition>
            <edition language="en">first edition</edition>
            <language current="true">en</language>
            <script current="true">Latn</script>
            <title type="main">Title</title>
            <title language="en" format="text/plain" type="resolution">RESOLUTION 1 (Andorra, 1204)</title>
            <title language="en" format="text/plain" type="resolution-placedate">Andorra, 1204</title>
            <date type="published">2010-09-08</date>
            <date type="published" format="ddMMMyyyy">8.IX.2010</date>
            <ext>
               <doctype language="">resolution</doctype>
               <doctype language="en">Resolution</doctype>
               <meeting>World Meeting on Stuff</meeting>
               <meeting-place>Andorra</meeting-place>
               <meeting-date>
                  <from>1204-04-01</from>
                  <to>1207-01-01</to>
               </meeting-date>
            </ext>
         </bibdata>
         <sections>
            <p class="zzSTDTitle1" align="center" displayorder="1">RESOLUTION 1 (Andorra, 1204)</p>
            <p align="center" class="zzSTDTitle2" displayorder="2">
               <em>(Andorra, 1204)</em>
               <fn id="_" reference="1" original-reference="H0" target="_">
                  <p>One fn</p>
                  <fmt-fn-label>
                     <span class="fmt-caption-label">
                        <sup>
                           <semx element="autonum" source="_">1</semx>
                        </sup>
                     </span>
                  </fmt-fn-label>
               </fn>
               <fn id="_" reference="2" original-reference="H1" target="_">
                  <p>Another fn</p>
                  <fmt-fn-label>
                     <span class="fmt-caption-label">
                        <sup>
                           <semx element="autonum" source="_">2</semx>
                        </sup>
                     </span>
                  </fmt-fn-label>
               </fn>
            </p>
            <p keep-with-next="true" class="supertitle" displayorder="3">
               <span class="fmt-element-name">SECTION</span>
               <semx element="autonum" source="A">1</semx>
            </p>
            <clause id="A" displayorder="4">
               <p>
                  Hello.
                  <fn reference="3" id="_" original-reference="3" target="_">
                     <p>Normal footnote</p>
                     <fmt-fn-label>
                        <span class="fmt-caption-label">
                           <sup>
                              <semx element="autonum" source="_">3</semx>
                           </sup>
                        </span>
                     </fmt-fn-label>
                  </fn>
               </p>
            </clause>
         </sections>
         <fmt-footnote-container>
            <fmt-fn-body id="_" target="_" reference="1">
               <semx element="fn" source="_">
                  <p>
                     <fmt-fn-label>
                        <span class="fmt-caption-label">
                           <sup>
                              <semx element="autonum" source="_">1</semx>
                           </sup>
                        </span>
                        <span class="fmt-caption-delim">
                           <tab/>
                        </span>
                     </fmt-fn-label>
                     One fn
                  </p>
               </semx>
            </fmt-fn-body>
            <fmt-fn-body id="_" target="_" reference="2">
               <semx element="fn" source="_">
                  <p>
                     <fmt-fn-label>
                        <span class="fmt-caption-label">
                           <sup>
                              <semx element="autonum" source="_">2</semx>
                           </sup>
                        </span>
                        <span class="fmt-caption-delim">
                           <tab/>
                        </span>
                     </fmt-fn-label>
                     Another fn
                  </p>
               </semx>
            </fmt-fn-body>
            <fmt-fn-body id="_" target="_" reference="3">
               <semx element="fn" source="_">
                  <p>
                     <fmt-fn-label>
                        <span class="fmt-caption-label">
                           <sup>
                              <semx element="autonum" source="_">3</semx>
                           </sup>
                        </span>
                        <span class="fmt-caption-delim">
                           <tab/>
                        </span>
                     </fmt-fn-label>
                     Normal footnote
                  </p>
               </semx>
            </fmt-fn-body>
         </fmt-footnote-container>
      </itu-standard>
    OUTPUT
    pres_output = Metanorma::Itu::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .gsub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "processes titles for revised resolutions" do
    input = <<~INPUT
      <itu-standard xmlns="https://www.calconnect.org/standards/itu">
      <bibdata>
      <docnumber>1</docnumber>
      <edition>2</edition>
      <language>en</language>
      <script>Latn</script>
      <title type="main">Title</title>
      <status>
      <stage>draft</stage>
      </status>
      <date type="published">2010-09-08</date>
      <ext>
      <doctype>resolution</doctype>
      <meeting>World Meeting on Stuff</meeting>
      <meeting-place>Andorra</meeting-place>
      <meeting-date><from>1204-04-01</from><to>1207-01-01</to></meeting-date>
      </ext>
      </bibdata>
      <sections>
      <clause/>
      </sections>
      </itu-standard>
    INPUT
    presxml = <<~OUTPUT
          <itu-standard xmlns='https://www.calconnect.org/standards/itu' type='presentation'>
        <bibdata>
        <docnumber>1</docnumber>
      <edition language=''>2</edition>
      <edition language='en'>second edition</edition>
          <language current='true'>en</language>
                 <script current='true'>Latn</script>
                 <title type='main'>Title</title>
                 <title language='en' format='text/plain' type='resolution'>RESOLUTION 1 (Rev. Andorra, 1204)</title>
      <title language='en' format='text/plain' type='resolution-placedate'>Andorra, 1204</title>
      <status> <stage>draft</stage> </status>
                 <date type='published'>2010-09-08</date>
                 <date type='published' format='ddMMMyyyy'>8.IX.2010</date>
                 <ext>
                   <doctype language=''>resolution</doctype>
                   <doctype language='en'>Resolution</doctype>
      <meeting>World Meeting on Stuff</meeting>
      <meeting-place>Andorra</meeting-place>
      <meeting-date><from>1204-04-01</from><to>1207-01-01</to></meeting-date>
                 </ext>
        </bibdata>
                  <sections>
            <p class="zzSTDTitle1" align="center" displayorder="1">RESOLUTION 1 (Rev. Andorra, 1204)</p>
            <p align="center" class="zzSTDTitle2" displayorder="2"><em>(Andorra, 1204)</em></p>
       <p keep-with-next="true" class="supertitle" displayorder="3">
         <span class="fmt-element-name">SECTION</span>
         <semx element="autonum" source="_">1</semx>
      </p>
      <clause id="_" displayorder="4"/>
          </sections>
      </itu-standard>
    OUTPUT
    pres_output = Metanorma::Itu::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .gsub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end
end
