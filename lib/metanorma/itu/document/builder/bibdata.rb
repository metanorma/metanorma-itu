# frozen_string_literal: true

require "date"
require "pubid"
require "relaton/itu"

Pubid.eager_load_flavors!

module Metanorma
  module Itu
    module Document
      class Builder < ::Metanorma::Document::Builder
        # The ITU bibliographic record: the Relaton ITU item built from the
        # document attributes — the ITU identifier (the Pubid ITU identifier
        # and its language variants), the ITU publisher organization, the
        # named persons and committees, the ITU extension (doctype, flavor,
        # structured identifier, questions, meeting, ip-notice-received),
        # dates, status, copyright, series and keywords.
        class Bibdata
          B = ::Relaton::Bib
          I = ::Relaton::Itu

          DATETYPES = %w[
            published accessed created implemented obsoleted confirmed
            updated corrected issued circulated unchanged received
            vote-started vote-ended announced
          ].freeze

          # The named-title attributes the ITU record carries besides the
          # main and annex titles.
          OTHER_TITLES = %w[
            subtitle amendment-title corrigendum-title collection-title
            slogan-title
          ].freeze

          ORGANIZATION_NAME_SHORT = "ITU"
          ORGANIZATION_NAME_LONG = "International Telecommunication Union"
          DEFAULT_SECTOR = "T"
          DEFAULT_DOCTYPE = "recommendation"

          # The committee attributes the ITU record reads, in the order the
          # legacy committee contributor nests them.
          COMMITTEE_TYPES = %w[bureau sector group subgroup workgroup].freeze

          # The ITU document attribute aliases the legacy
          # metadata_committee_prep reads the committee attributes through:
          # the canonical committee attribute maps onto the legacy spelling
          # the document states.
          ALIASES = {
            "group-type" => "grouptype",
            "group-acronym" => "groupacronym",
            "group-year-start" => "groupyearstart",
            "group-year-end" => "groupyearend",
          }.freeze

          # The Relaton series vocabulary: the ITU main, secondary and
          # tertiary series.
          SERIES_TYPES = { "series" => "main", "series1" => "secondary",
                           "series2" => "tertiary" }.freeze

          # The study period the editorial groups work under: the
          # `group-year-start` / `group-year-end` attributes, defaulting to
          # the current two-year study period.
          class StudyPeriod < Lutaml::Model::Serializable
            attribute :start, :string
            attribute :end, :string

            xml do
              map_element "start", to: :start
              map_element "end", to: :end
            end
          end

          # The ITU extension as the legacy semantic XML carries it: the
          # study period (part of the ITU RNG, absent from the Relaton ITU
          # model) and no schema-version attribute.
          class Ext < I::Ext
            attribute :studyperiod, StudyPeriod

            xml do
              map_element "studyperiod", to: :studyperiod
            end

            def schema_version = nil
          end

          def self.build(node, converter: nil, document: nil)
            new(node, converter, document).build
          end

          def initialize(node, converter = nil, document = nil)
            @node = node
            @converter = converter
            @document = document
          end

          def build
            item = I::ItemData.new(
              type: "standard",
              title: titles,
              docidentifier: identifiers,
              docnumber: attr("docnumber"),
              date: dates,
              contributor: contributors,
              edition: edition,
              version: version,
              language: [language],
              script: [script],
              status: status,
              copyright: copyright,
              series: series,
              keyword: keywords,
            )
            item.ext = extension
            item.schema_version = nil
            item
          end

          private

          def attr(name)
            name = name.to_s
            value = @node.attr(name)
            return value unless value.nil?

            alias_name = ALIASES[name]
            alias_name ? @node.attr(alias_name) : nil
          end

          def blank?(value)
            value.nil? || value.to_s.strip.empty?
          end

          def language
            value = attr("language") || @converter&.lang
            blank?(value) ? "en" : value.to_s
          end

          def script
            value = attr("script") || @converter&.script
            blank?(value) ? Metanorma::Utils.default_script(language) : value.to_s
          end

          def doctype_code
            value = attr("doctype")
            return DEFAULT_DOCTYPE if blank?(value)

            code = value.to_s.strip.gsub(/\s+/, "-").downcase
            code == "article" ? DEFAULT_DOCTYPE : code
          end

          # ---- titles ----

          def titles
            list = main_titles
            if list.empty? && !blank?(document_title)
              list << title_model(document_title, language, "main")
            end
            list.concat(other_title_entries)
            list
          end

          # The main and annex titles in every language: the default
          # language's `title` / `title-main` and `annextitle`, and the
          # `title-<lang>` and `annextitle-<lang>` variants.
          def main_titles
            list = []
            languages.each do |lang|
              default = lang == language
              text = default ? attr("title") : nil
              text = attr("title-#{lang}") if blank?(text)
              has_main = !blank?(text)
              list << title_model(text, lang, "main") if has_main

              annex = attr("annextitle-#{lang}")
              annex = attr("annextitle") if default && blank?(annex)
              if (default ? has_main : true) && !blank?(annex)
                list << title_model(annex, lang, "annex")
              end
            end
            list
          end

          # The subtitle and named-title variants in the default language
          # and in every other language suffix.
          def other_title_entries
            list = []
            OTHER_TITLES.each do |name|
              type = name.sub("-title", "")
              value = attr(name)
              value = attr("#{name}-#{language}") if blank?(value)
              list << title_model(value, language, type) unless blank?(value)
              @node.attributes.each do |key, v|
                match = /\A#{Regexp.escape(name)}-(?<lang>.+)\z/.match(key.to_s)
                next unless match
                next if match[:lang] == language
                next if blank?(v)

                list << title_model(v, match[:lang], type)
              end
            end
            list
          end

          # The document language first, then every other language a
          # `title-<lang>` attribute names.
          def languages
            others = @node.attributes.keys.filter_map do |key|
              match = /\A(?:annex)?title-(?<lang>.+)\z/.match(key.to_s)
              match[:lang] if match && match[:lang] != language
            end.uniq
            [language, *others]
          end

          def title_model(text, lang, type)
            B::Title.new(
              type: type,
              content: Metanorma::Utils.smartformat(text.to_s),
              language: lang,
            )
          end

          def document_title
            title = @document&.title
            return title unless blank?(title)

            Array(@document&.children).find do |node|
              node.is_a?(Ceradoc::CoreModel::HeaderElement) &&
                node.document_title?
            end&.title
          end

          # ---- identifiers ----

          def identifiers
            primary_identifiers + nonprimary_identifiers
          end

          def primary_identifiers
            return [] if blank?(attr("docnumber"))

            params = itu_id_params
            lang_id = itu_id_lang(params)
            [
              B::Docidentifier.new(
                type: "ITU",
                content: itu_id_default(params).to_s(i18n_lang: language),
                primary: true,
              ),
              B::Docidentifier.new(
                type: "ITU-lang",
                content: lang_id.to_s(language: language,
                                      i18n_lang: language),
              ),
              B::Docidentifier.new(
                type: "ITU-lang-long",
                content: lang_id.to_s(language: language,
                                      i18n_lang: language, format: :long),
              ),
            ]
          end

          def nonprimary_identifiers
            list = [["provisional-name", "ITU-provisional"],
                    ["td-number", "ITU-TemporaryDocument"],
                    ["common-text-docnumber", "ISO"]].filter_map do |name, type|
              value = attr(name)
              next if blank?(value)

              B::Docidentifier.new(type: type, content: value.to_s)
            end
            recommendations = attr("recommendationnumber")
            unless blank?(recommendations)
              recommendations.to_s.split("/").each do |number|
                list << B::Docidentifier.new(type: "ITU-Recommendation",
                                             content: number.to_s.strip)
              end
            end
            list
          end

          # ---- the ITU Pubid identifier ----

          def itu_id_params
            resolve_itu_id(itu_id_params_core.merge(itu_id_params_add))
          end

          def resolve_itu_id(params)
            case doctype_code
            when "service-publication"
              { type: :annex, base: params.merge(series: "OB") }
            when "contribution"
              params.merge(type: :contribution)
            else
              params
            end
          end

          def itu_id_params_core
            publishers = itu_id_publishers
            params = { sector: itu_id_params_sector,
                       publisher: publishers.first,
                       copublisher: publishers[1..] }.compact
            params.merge!(itu_id_params_number(attr("docnumber").to_s))
            params.delete(:copublisher) if params[:copublisher].to_a.empty?
            params
          end

          def itu_id_publishers
            (attr("publisher") || ORGANIZATION_NAME_SHORT).to_s
              .split(/[;,]/).map(&:strip)
              .map { |name| org_abbrev[name] || name }
          end

          def org_abbrev
            { ORGANIZATION_NAME_LONG => ORGANIZATION_NAME_SHORT }
          end

          def itu_id_params_sector
            return nil if attr("doctype").to_s == "service-publication"

            blank?(attr("bureau")) ? DEFAULT_SECTOR : attr("bureau").to_s
          end

          def itu_id_params_number(number)
            match = /\A(?:(?<series>[A-Z])\.)?(?<number>\d+)\z/.match(number)
            if match
              { series: match[:series], number: match[:number] }.compact
            else
              { number: number }
            end
          end

          def itu_id_params_add
            params = { part: attr("partnumber") }
            if doctype_code == "contribution"
              params[:series] = attr("group-acronym") ||
                attr("group")&.sub("Study Group ", "SG")
            end
            params.compact.reject { |_, value| value.to_s.empty? }
          end

          def itu_id_default(params)
            params = params.dup
            params[:base] &&= itu_id_default(params[:base])
            itu_pubid(params)
          end

          def itu_id_lang(params)
            params = params.dup
            params[:base] &&= itu_id_lang(params[:base])
            params[:language] = language
            itu_pubid(params)
          end

          # The Pubid ITU identifier from the flat converter params (sector,
          # series, number, part, publisher, language, base).
          def itu_pubid(params)
            case params[:type]
            when :annex
              return ::Pubid::Itu::Identifiers::Annex.new(
                base: params[:base], language: params[:language],
              )
            when :contribution
              return ::Pubid::Itu::Identifiers::Contribution.new(
                **itu_pubid_components(params),
              )
            end

            attrs = itu_pubid_components(params)
            klass = params[:series] == "OB" ?
                      ::Pubid::Itu::Identifiers::SpecialPublication :
                      ::Pubid::Itu::Identifier
            klass.new(**attrs)
          end

          def itu_pubid_components(params)
            attrs = {}
            if params[:sector]
              attrs[:sector] = ::Pubid::Itu::Components::Sector.new(
                { sector: params[:sector] },
              )
            end
            if params[:series]
              attrs[:series] = ::Pubid::Itu::Components::Series.new(
                { series: params[:series] },
              )
            end
            if params[:number] || params[:part]
              attrs[:code] = ::Pubid::Itu::Components::Code.new(
                number: params[:number], parts: Array(params[:part]).compact,
              )
            end
            attrs[:publisher] = params[:publisher] if params[:publisher]
            attrs[:language] = params[:language] if params[:language]
            attrs[:base] = params[:base] if params[:base]
            attrs
          end

          # ---- dates ----

          def dates
            list = DATETYPES.filter_map do |type|
              value = attr("#{type}-date")
              B::Date.new(type: type, at: value.to_s) unless blank?(value)
            end
            @node.attributes.each_key do |name|
              next unless name == "date" || /\Adate_\d+\z/.match?(name)

              type, value = attr(name).to_s.split(/ /, 2)
              list << B::Date.new(type: type, at: value) if type
            end
            list << B::Date.new(type: "updated", at: attr("revdate")) unless
              blank?(attr("revdate"))
            list
          end

          # ---- contributors ----

          def contributors
            list = []
            list.concat(organizational_contributors("corporate-author", "author"))
            if attr("corporate-author").nil?
              list.concat(organizational_publishers(%w(publisher pub), "author"))
            end
            list.concat(personal_contributors)
            list.concat(committee_contributors)
            list.concat(organizational_publishers(%w(publisher pub), "publisher"))
            list.concat(organizational_contributors("sponsor", "enabler"))
            list.concat(organizational_contributors("authorizer", "authorizer"))
            list
          end

          # The organizations a document attribute names in a role; a blank
          # attribute contributes nothing.
          def organizational_contributors(name, role)
            value = attr(name)
            return [] if blank?(value)

            value.to_s.split(/[;,]/).map do |organization|
              contributor(role, organization.strip)
            end
          end

          # The publisher organization in a role: the attribute's
          # organizations, else the flavor's default publisher.
          def organizational_publishers(names, role)
            value = names.filter_map { |name| attr(name) }
                         .find { |entry| !blank?(entry) }
            return [contributor(role, default_publisher)] if value.nil?

            value.to_s.split(/[;,]/).map do |organization|
              contributor(role, organization.strip)
            end
          end

          def contributor(role, organization, description: nil)
            role_model = B::Contributor::Role.new(
              type: role,
              description: (description ?
                [B::LocalizedMarkedUpString.new(content: description)] : []),
            )
            B::Contributor.new(
              role: [role_model],
              organization: organization_model(organization),
            )
          end

          def default_publisher
            label = i18n_label("international_telecommunication_union")
            blank?(label) ? ORGANIZATION_NAME_LONG : label
          end

          def i18n_label(key)
            i18n = @converter&.i18n
            return nil unless i18n.respond_to?(:get)

            labels = i18n.get
            labels[key.to_s] if labels.is_a?(Hash)
          rescue StandardError
            nil
          end

          # An organization named by the document: the ITU organization
          # carries its abbreviation; another organization keeps its name.
          def organization_model(name)
            name = name.to_s.strip
            if [ORGANIZATION_NAME_LONG, ORGANIZATION_NAME_SHORT].include?(name)
              return organization(ORGANIZATION_NAME_LONG,
                                  ORGANIZATION_NAME_SHORT)
            end

            organization(name)
          end

          def organization(name, abbreviation = nil, address: nil)
            org = B::Organization.new(
              name: [B::TypedLocalizedString.new(content: name)],
            )
            org.abbreviation = B::LocalizedString.new(content: abbreviation) if
              abbreviation
            org.address = address if address
            org
          end

          # ---- personal authors ----

          # The persons the `fullname` / `surname` attributes name, in the
          # attribute-suffix order (``, `_2`, ...).
          def personal_contributors
            list = []
            list << personal_contributor("") if personal_named?("")
            number = 2
            loop do
              suffix = "_#{number}"
              break unless personal_named?(suffix)

              list << personal_contributor(suffix)
              number += 1
            end
            list
          end

          def personal_named?(suffix)
            !blank?(attr("fullname#{suffix}")) ||
              !blank?(attr("surname#{suffix}"))
          end

          def personal_contributor(suffix)
            B::Contributor.new(
              role: [personal_role(suffix)],
              person: B::Person.new(
                name: personal_name(suffix),
                credential: personal_credentials(suffix),
                affiliation: personal_affiliation(suffix),
                phone: personal_phones(suffix),
                email: personal_strings(attr("email#{suffix}")),
                uri: personal_strings(attr("contributor-uri#{suffix}")),
              ),
            )
          end

          # ITU reads a rapporteur as an editor role.
          def personal_role(suffix)
            value = attr("role#{suffix}")
            type = blank?(value) ? "author" : value.to_s.strip.downcase
            return B::Contributor::Role.new(type: "editor") if
              type == "rapporteur"

            B::Contributor::Role.new(
              type: type,
              description: personal_strings(attr("role-description#{suffix}"))
                .map { |text| B::LocalizedMarkedUpString.new(content: text) },
            )
          end

          def personal_strings(value)
            blank?(value) ? [] : Array(value.to_s.split(/[,;]/).map(&:strip))
          end

          def personal_name(suffix)
            fullname = attr("fullname#{suffix}")
            unless blank?(fullname)
              return B::FullName.new(
                completename: B::LocalizedString.new(content: fullname.to_s),
              )
            end

            name = B::FullName.new(
              surname: localized(attr("surname#{suffix}")),
            )
            given = attr("givenname#{suffix}")
            name.forename = [B::FullNameType::Forename.new(
                               content: given.to_s,
                             )] unless blank?(given)
            name.formatted_initials = localized(attr("initials#{suffix}"))
            name
          end

          def localized(value)
            blank?(value) ? nil : B::LocalizedString.new(content: value.to_s)
          end

          def personal_credentials(suffix)
            personal_strings(attr("contributor-credentials#{suffix}"))
          end

          def personal_affiliation(suffix)
            organization_name = attr("affiliation#{suffix}")
            position = attr("contributor-position#{suffix}")
            return [] if blank?(organization_name) && blank?(position)

            affiliation = B::Affiliation.new
            unless blank?(position)
              affiliation.name = B::LocalizedString.new(content: position.to_s)
            end
            if !blank?(organization_name)
              address = attr("address#{suffix}")
              org = if blank?(address)
                      organization(organization_name.to_s)
                    else
                      organization(organization_name.to_s, nil,
                                   address: [B::Address.new(
                                     formatted_address: address.to_s
                                       .gsub(/ \+\n/, "<br/>"),
                                   )])
                    end
              affiliation.organization = org
            end
            [affiliation]
          end

          def personal_phones(suffix)
            list = []
            unless blank?(attr("phone#{suffix}"))
              list << B::Phone.new(content: attr("phone#{suffix}").to_s)
            end
            unless blank?(attr("fax#{suffix}"))
              list << B::Phone.new(type: "fax", content: attr("fax#{suffix}").to_s)
            end
            list
          end

          # ---- committee contributors ----

          # The committee (bureau, sector, group, ...) the document names,
          # as an author organization of the ITU with the committee's
          # subdivisions.
          def committee_contributors
            return [] if committee_subdivisions.empty?

            org = organization(ORGANIZATION_NAME_LONG, ORGANIZATION_NAME_SHORT)
            org.subdivision = committee_subdivisions
            role_model = B::Contributor::Role.new(
              type: "author",
              description: [B::LocalizedMarkedUpString.new(content: "committee")],
            )
            [B::Contributor.new(role: [role_model], organization: org)]
          end

          def committee_subdivisions
            COMMITTEE_TYPES.filter_map do |type|
              number = attr("#{type}-number")
              name = blank?(number) ? attr(type) : number
              next if blank?(name)

              subdivision = B::Subdivision.new(
                type: type.sub(/\Aapproval-/, "").tr("-", " ").capitalize,
                name: [B::TypedLocalizedString.new(content: name.to_s)],
              )
              subdivision.subtype = attr("#{type}-type").to_s unless
                blank?(attr("#{type}-type"))
              abbreviation = attr("#{type}_abbr")
              subdivision.abbreviation =
                B::LocalizedString.new(content: abbreviation.to_s) unless
                blank?(abbreviation)
              subdivision
            end
          end

          # ---- edition, version, status, copyright, series, keywords ----

          def edition
            value = attr("edition")
            blank?(value) ? nil : B::Edition.new(content: value.to_s)
          end

          def version
            value = attr("version")
            value = attr("draft") if blank?(value)
            blank?(value) ? nil : B::Version.new(content: value.to_s)
          end

          def status
            stage = attr("status") || attr("docstage")
            stage = "draft" if @node.attributes.key?("draft")
            stage = "published" if blank?(stage)
            substage = attr("docsubstage") || attr("substage")
            B::Status.new(
              stage: B::Status::Stage.new(
                content: stage.to_s, abbreviation: attr("docstage-abbrev"),
              ),
              substage: (substage ?
                B::Status::Stage.new(content: substage.to_s) : nil),
              iteration: attr("iteration"),
            )
          end

          def copyright
            holder = attr("copyright-holder")
            holder ||= attr("publisher") || attr("pub")
            holder = default_publisher if blank?(holder)
            [
              B::Copyright.new(
                from: (attr("copyright-year") || Date.today.year).to_s,
                owner: [B::ContributionInfo.new(
                          organization: organization_model(holder),
                        )],
              ),
            ]
          end

          def series
            SERIES_TYPES.filter_map do |name, type|
              value = attr(name)
              next if blank?(value)

              B::Series.new(type: type, title: [B::Title.new(content: value.to_s)])
            end
          end

          def keywords
            value = attr("keywords")
            return [] if blank?(value)

            value.to_s.split(/, */).sort.filter_map.with_index do |keyword, index|
              next if keyword.empty?

              text = index.zero? ?
                       Metanorma::Utils.strict_capitalize_first(keyword) :
                       keyword
              ::Metanorma::Document::Relaton::Keyword.new(content: text)
            end
          end

          # ---- extension ----

          def extension
            attrs = {
              doctype: doctype,
              structuredidentifier: structured_identifier,
              ip_notice_received: ip_notice_received,
              studyperiod: study_period,
            }
            questions = self.questions
            attrs[:question] = questions unless questions.empty?
            attrs[:meeting] = meeting if meeting
            unless blank?(attr("meeting-place"))
              attrs[:meeting_place] = attr("meeting-place").to_s
            end
            attrs[:meeting_date] = meeting_date if meeting_date
            unless blank?(attr("intended-type"))
              value = attr("intended-type").to_s
              attrs[:intended_type] = value if %w[R C TD].include?(value)
            end
            attrs[:source] = attr("source").to_s unless blank?(attr("source"))
            Ext.new(**attrs)
          end

          # The ITU study period: the group-year-start/group-year-end
          # attributes, else the current two-year study period.
          def study_period
            start_year = attr("group-year-start")
            if blank?(start_year)
              start_year = Date.today.year - (Date.today.year % 2)
            end
            end_year = attr("group-year-end")
            end_year = start_year.to_i + 2 if blank?(end_year)
            StudyPeriod.new(start: start_year.to_s, end: end_year.to_s)
          end

          def doctype
            return nil unless I::Doctype::TYPES.include?(doctype_code)

            I::Doctype.new(content: doctype_code)
          end

          def structured_identifier
            attrs = { docnumber: attr("docnumber") }
            bureau = attr("bureau")
            attrs[:bureau] = bureau.to_s unless
              blank?(bureau) || !(%w[T D R].include?(bureau.to_s))
            annexid = attr("annexid")
            attrs[:annexid] = annexid.to_s unless blank?(annexid)
            %w(amendment corrigendum).each do |name|
              number = attr("#{name}-number")
              attrs[name.to_sym] = number.to_i if present_integer?(number)
            end
            I::StructuredIdentifier.new(**attrs)
          end

          def present_integer?(value)
            !blank?(value) && /\A\d+\z/.match?(value.to_s.strip)
          end

          def ip_notice_received
            value = attr("ip-notice-received")
            !%w[false no 0].include?((value || "false").to_s.strip.downcase)
          end

          def questions
            value = attr("question")
            return [] if blank?(value)

            value.to_s.split(",").filter_map do |entry|
              identifier, name = entry.to_s.split(":", 2).map(&:strip)
              next if blank?(identifier)

              I::Question.new(identifier: identifier, name: name)
            end
          end

          def meeting
            value = attr("meeting")
            return nil if blank?(value)

            I::Meeting.new(content: value.to_s, acronym: attr("meeting-acronym"))
          end

          def meeting_date
            value = attr("meeting-date")
            return nil if blank?(value)

            parts = value.to_s.split("/")
            parts.size > 1 ? I::MeetingDate.new(from: parts[0], to: parts[1]) :
                             I::MeetingDate.new(at: parts[0])
          end
        end
      end
    end
  end
end
