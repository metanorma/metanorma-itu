require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Itu do
  it "processes simple terms & definitions" do
    input = <<~INPUT
              <itu-standard xmlns="http://riboseinc.com/isoxml">
      <sections>
      <terms id="H" obligation="normative"><title>Terms</title>
        <term id="J">
        <preferred><expression><name>Term2</name></expression></preferred>
        <definition><verbal-definition><p>This is a journey into sound</p></verbal-definition></definition>
        <source><origin citeas="XYZ">x y z</origin></source>
        <termnote id="J1" keep-with-next="true" keep-lines-together="true"><p>This is a note</p></termnote>
      </term>
        <term id="K">
        <preferred><expression><name>Term3</name></expression></preferred>
        <definition><verbal-definition><p>This is a journey into sound</p></verbal-definition></definition>
        <source><origin citeas="XYZ">x y z</origin></source>
        <termnote id="J2"><p>This is a note</p></termnote>
        <termnote id="J3"><p>This is a note</p></termnote>
      </term>
       </terms>
       </sections>
       </itu-standard>
    INPUT

    presxml = <<~INPUT
       <itu-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title depth="1" id="_">Table of Contents</fmt-title>
             </clause>
          </preface>
          <sections>
             <terms id="H" obligation="normative" displayorder="2">
                <title id="_">Terms</title>
                <fmt-title depth="1" id="_">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="H">1</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Terms</semx>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">clause</span>
                   <semx element="autonum" source="H">1</semx>
                </fmt-xref-label>
                <term id="J">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="J">1</semx>
                         <span class="fmt-clause-delim">.</span>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">clause</span>
                      <semx element="autonum" source="H">1</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="J">1</semx>
                   </fmt-xref-label>
                   <preferred id="_">
                      <expression>
                         <name id="_">Term2</name>
                      </expression>
                   </preferred>
                   <fmt-preferred>
                      <semx element="preferred" source="_">
                         <strong>
                            <semx element="expression/name" source="_">Term2</semx>
                         </strong>
                         :
                      </semx>
                   </fmt-preferred>
                   <definition id="_">
                      <verbal-definition>
                         <p>This is a journey into sound</p>
                      </verbal-definition>
                   </definition>
                   <fmt-definition id="_">
                      <semx element="definition" source="_">
                         <p>This is a journey into sound</p>
                      </semx>
                   </fmt-definition>
                   <source id="_">
                      <origin citeas="XYZ">x y z</origin>
                   </source>
                   <fmt-termsource>
                      <semx element="source" source="_">
                         <origin citeas="XYZ" id="_">x y z</origin>
                         <semx element="origin" source="_">
                            <fmt-origin citeas="[XYZ]">x y z</fmt-origin>
                         </semx>
                      </semx>
                   </fmt-termsource>
                   <termnote id="J1" keep-with-next="true" keep-lines-together="true" autonum="">
                      <fmt-name id="_">
                         <span class="fmt-caption-label">
                            <span class="fmt-element-name">NOTE</span>
                         </span>
                         <span class="fmt-label-delim"> – </span>
                      </fmt-name>
                      <fmt-xref-label>
                         <span class="fmt-element-name">clause</span>
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="J">1</semx>
                         <span class="fmt-comma">,</span>
                         <span class="fmt-element-name">Note</span>
                      </fmt-xref-label>
                      <p>This is a note</p>
                   </termnote>
                </term>
                <term id="K">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="K">2</semx>
                         <span class="fmt-clause-delim">.</span>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">clause</span>
                      <semx element="autonum" source="H">1</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="K">2</semx>
                   </fmt-xref-label>
                   <preferred id="_">
                      <expression>
                         <name id="_">Term3</name>
                      </expression>
                   </preferred>
                   <fmt-preferred>
                      <semx element="preferred" source="_">
                         <strong>
                            <semx element="expression/name" source="_">Term3</semx>
                         </strong>
                         :
                      </semx>
                   </fmt-preferred>
                   <definition id="_">
                      <verbal-definition>
                         <p>This is a journey into sound</p>
                      </verbal-definition>
                   </definition>
                   <fmt-definition id="_">
                      <semx element="definition" source="_">
                         <p>This is a journey into sound</p>
                      </semx>
                   </fmt-definition>
                   <source id="_">
                      <origin citeas="XYZ">x y z</origin>
                   </source>
                   <fmt-termsource>
                      <semx element="source" source="_">
                         <origin citeas="XYZ" id="_">x y z</origin>
                         <semx element="origin" source="_">
                            <fmt-origin citeas="[XYZ]">x y z</fmt-origin>
                         </semx>
                      </semx>
                   </fmt-termsource>
                   <termnote id="J2" autonum="1">
                      <fmt-name id="_">
                         <span class="fmt-caption-label">
                            <span class="fmt-element-name">NOTE</span>
                            <semx element="autonum" source="J2">1</semx>
                         </span>
                         <span class="fmt-label-delim"> – </span>
                      </fmt-name>
                      <fmt-xref-label>
                         <span class="fmt-element-name">clause</span>
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="K">2</semx>
                         <span class="fmt-comma">,</span>
                         <span class="fmt-element-name">Note</span>
                         <semx element="autonum" source="J2">1</semx>
                      </fmt-xref-label>
                      <p>This is a note</p>
                   </termnote>
                   <termnote id="J3" autonum="2">
                      <fmt-name id="_">
                         <span class="fmt-caption-label">
                            <span class="fmt-element-name">NOTE</span>
                            <semx element="autonum" source="J3">2</semx>
                         </span>
                         <span class="fmt-label-delim"> – </span>
                      </fmt-name>
                      <fmt-xref-label>
                         <span class="fmt-element-name">clause</span>
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="K">2</semx>
                         <span class="fmt-comma">,</span>
                         <span class="fmt-element-name">Note</span>
                         <semx element="autonum" source="J3">2</semx>
                      </fmt-xref-label>
                      <p>This is a note</p>
                   </termnote>
                </term>
             </terms>
          </sections>
       </itu-standard>
    INPUT

    pres_output = Metanorma::Itu::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .gsub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "postprocesses simple terms & definitions" do
    FileUtils.rm_f "test.html"
    FileUtils.rm_f "test.doc"
    input = <<~INPUT
      <itu-standard xmlns="http://riboseinc.com/isoxml">
      <preface/><sections>
      <terms id="H" obligation="normative"><title>Terms</title>
        <term id="J">
        <preferred><expression><name>Term2</name></expression></preferred>
        <definition><p>This is a journey into sound</p></definition>
        <source><origin citeas="XYZ">x y z</origin></source>
        <termnote id="J1"><p>This is a note</p></termnote>
      </term>
       </terms>
       </sections>
       </itu-standard>
    INPUT
    presxml = <<~INPUT
       <itu-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title depth="1" id="_">Table of Contents</fmt-title>
             </clause>
          </preface>
          <sections>
             <terms id="H" obligation="normative" displayorder="2">
                <title id="_">Terms</title>
                <fmt-title depth="1" id="_">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="H">1</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Terms</semx>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">clause</span>
                   <semx element="autonum" source="H">1</semx>
                </fmt-xref-label>
                <term id="J">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="J">1</semx>
                         <span class="fmt-clause-delim">.</span>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">clause</span>
                      <semx element="autonum" source="H">1</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="J">1</semx>
                   </fmt-xref-label>
                   <preferred id="_">
                      <expression>
                         <name id="_">Term2</name>
                      </expression>
                   </preferred>
                   <fmt-preferred>
                      <semx element="preferred" source="_">
                         <strong>
                            <semx element="expression/name" source="_">Term2</semx>
                         </strong>
                         :
                      </semx>
                   </fmt-preferred>
                   <definition id="_">
                      <p>This is a journey into sound</p>
                   </definition>
                   <fmt-definition id="_">
                      <semx element="definition" source="_">
                         <p>This is a journey into sound</p>
                      </semx>
                   </fmt-definition>
                   <source id="_">
                      <origin citeas="XYZ">x y z</origin>
                   </source>
                   <fmt-termsource>
                      <semx element="source" source="_">
                         <origin citeas="XYZ" id="_">x y z</origin>
                         <semx element="origin" source="_">
                            <fmt-origin citeas="[XYZ]">x y z</fmt-origin>
                         </semx>
                      </semx>
                   </fmt-termsource>
                   <termnote id="J1" autonum="">
                      <fmt-name id="_">
                         <span class="fmt-caption-label">
                            <span class="fmt-element-name">NOTE</span>
                         </span>
                         <span class="fmt-label-delim"> – </span>
                      </fmt-name>
                      <fmt-xref-label>
                         <span class="fmt-element-name">clause</span>
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="J">1</semx>
                         <span class="fmt-comma">,</span>
                         <span class="fmt-element-name">Note</span>
                      </fmt-xref-label>
                      <p>This is a note</p>
                   </termnote>
                </term>
             </terms>
          </sections>
       </itu-standard>
    INPUT
    pres_output = Metanorma::Itu::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .gsub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end

  it "processes terms & definitions subclauses with external, internal, and empty definitions" do
    input = <<~INPUT
         <itu-standard xmlns="http://riboseinc.com/isoxml">
               <termdocsource type="inline" bibitemid="ISO712"/>
               <preface>
             </preface><sections>
             <clause id="G"><title>Terms, Definitions, Symbols and Abbreviated Terms</title>
             <terms id="H" obligation="normative"><title>Terms defined in this recommendation</title>
               <term id="J">
               <preferred><expression><name>Term2</name></expression></preferred>
             </term>
             </terms>
             <terms id="I" obligation="normative"><title>Terms defined elsewhere</title>
               <term id="K">
               <preferred><expression><name>Term2</name></expression></preferred>
             </term>
             </terms>
             <terms id="L" obligation="normative"><title>Other terms</title>
             </terms>
             </clause>
              </sections>
              <bibliography>
              <references id="_normative_references" obligation="informative" normative="true"><title>References</title>
      <bibitem id="ISO712" type="standard">
        <formattedref format="text/plain"><em>Cereals and cereal products?~@~I?~@~T?~@~IDetermination of moisture content?~@~I?~@~T?~@~IReference method</em>.</formattedref>
        <docidentifier>ISO 712</docidentifier>
      </bibitem></references>
      </bibliography>
              </itu-standard>
    INPUT
    presxml = <<~INPUT
       <itu-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <termdocsource type="inline" bibitemid="ISO712"/>
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title depth="1" id="_">Table of Contents</fmt-title>
             </clause>
          </preface>
          <sections>
             <clause id="G" displayorder="3">
                <title id="_">Terms, Definitions, Symbols and Abbreviated Terms</title>
                <fmt-title depth="1" id="_">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="G">2</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Terms, Definitions, Symbols and Abbreviated Terms</semx>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">clause</span>
                   <semx element="autonum" source="G">2</semx>
                </fmt-xref-label>
                <terms id="H" obligation="normative">
                   <title id="_">Terms defined in this recommendation</title>
                   <fmt-title depth="2" id="_">
                      <span class="fmt-caption-label">
                         <semx element="autonum" source="G">2</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-clause-delim">.</span>
                      </span>
                      <span class="fmt-caption-delim">
                         <tab/>
                      </span>
                      <semx element="title" source="_">Terms defined in this recommendation</semx>
                   </fmt-title>
                   <fmt-xref-label>
                      <span class="fmt-element-name">clause</span>
                      <semx element="autonum" source="G">2</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="H">1</semx>
                   </fmt-xref-label>
                   <term id="J">
                      <fmt-name id="_">
                         <span class="fmt-caption-label">
                            <semx element="autonum" source="G">2</semx>
                            <span class="fmt-autonum-delim">.</span>
                            <semx element="autonum" source="H">1</semx>
                            <span class="fmt-autonum-delim">.</span>
                            <semx element="autonum" source="J">1</semx>
                            <span class="fmt-clause-delim">.</span>
                         </span>
                      </fmt-name>
                      <fmt-xref-label>
                         <span class="fmt-element-name">clause</span>
                         <semx element="autonum" source="G">2</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="H">1</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="J">1</semx>
                      </fmt-xref-label>
                      <preferred id="_">
                         <expression>
                            <name id="_">Term2</name>
                         </expression>
                      </preferred>
                      <fmt-preferred>
                         <semx element="preferred" source="_">
                            <strong>
                               <semx element="expression/name" source="_">Term2</semx>
                            </strong>
                            :
                         </semx>
                      </fmt-preferred>
                   </term>
                </terms>
                <terms id="I" obligation="normative">
                   <title id="_">Terms defined elsewhere</title>
                   <fmt-title depth="2" id="_">
                      <span class="fmt-caption-label">
                         <semx element="autonum" source="G">2</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="I">2</semx>
                         <span class="fmt-clause-delim">.</span>
                      </span>
                      <span class="fmt-caption-delim">
                         <tab/>
                      </span>
                      <semx element="title" source="_">Terms defined elsewhere</semx>
                   </fmt-title>
                   <fmt-xref-label>
                      <span class="fmt-element-name">clause</span>
                      <semx element="autonum" source="G">2</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="I">2</semx>
                   </fmt-xref-label>
                   <term id="K">
                      <fmt-name id="_">
                         <span class="fmt-caption-label">
                            <semx element="autonum" source="G">2</semx>
                            <span class="fmt-autonum-delim">.</span>
                            <semx element="autonum" source="I">2</semx>
                            <span class="fmt-autonum-delim">.</span>
                            <semx element="autonum" source="K">1</semx>
                            <span class="fmt-clause-delim">.</span>
                         </span>
                      </fmt-name>
                      <fmt-xref-label>
                         <span class="fmt-element-name">clause</span>
                         <semx element="autonum" source="G">2</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="I">2</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="K">1</semx>
                      </fmt-xref-label>
                      <preferred id="_">
                         <expression>
                            <name id="_">Term2</name>
                         </expression>
                      </preferred>
                      <fmt-preferred>
                         <semx element="preferred" source="_">
                            <strong>
                               <semx element="expression/name" source="_">Term2</semx>
                            </strong>
                            :
                         </semx>
                      </fmt-preferred>
                   </term>
                </terms>
                <terms id="L" obligation="normative">
                   <title id="_">Other terms</title>
                   <fmt-title depth="2" id="_">
                      <span class="fmt-caption-label">
                         <semx element="autonum" source="G">2</semx>
                         <span class="fmt-autonum-delim">.</span>
                         <semx element="autonum" source="L">3</semx>
                         <span class="fmt-clause-delim">.</span>
                      </span>
                      <span class="fmt-caption-delim">
                         <tab/>
                      </span>
                      <semx element="title" source="_">Other terms</semx>
                   </fmt-title>
                   <fmt-xref-label>
                      <span class="fmt-element-name">clause</span>
                      <semx element="autonum" source="G">2</semx>
                      <span class="fmt-autonum-delim">.</span>
                      <semx element="autonum" source="L">3</semx>
                   </fmt-xref-label>
                </terms>
             </clause>
             <references id="_" obligation="informative" normative="true" displayorder="2">
                <title id="_">References</title>
                <fmt-title depth="1" id="_">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="_">1</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">References</semx>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">clause</span>
                   <semx element="autonum" source="_">1</semx>
                </fmt-xref-label>
                <bibitem id="ISO712" type="standard">
                   <biblio-tag>[ISO 712]</biblio-tag>
                   <formattedref format="text/plain">
                      ISO 712,
                      <em>Cereals and cereal products?~@~I?~@~T?~@~IDetermination of moisture content?~@~I?~@~T?~@~IReference method</em>
                      .
                   </formattedref>
                   <docidentifier>ISO 712</docidentifier>
                   <docidentifier scope="biblio-tag">ISO 712</docidentifier>
                </bibitem>
             </references>
          </sections>
          <bibliography>
               
       </bibliography>
       </itu-standard>
    INPUT
    pres_output = Metanorma::Itu::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .gsub(%r{<localized-strings>.*</localized-strings>}m, "")))
      .to be_xml_equivalent_to presxml
  end
end
