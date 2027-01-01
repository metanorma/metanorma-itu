# frozen_string_literal: true

require "isodoc"
require_relative "../../../isodoc/itu/i18n"

module Metanorma
  module Itu
    module Html
      # The ITU cover, after the native title page: the organization, the
      # sector and the document number with its date, the bureau, the
      # series, the titles, the status and the type of document.
      module Cover
        BUREAUX = { "T" => "tsb_full", "D" => "bdt_full",
                    "R" => "br_full" }.freeze

        def render_coverpage(doc)
          bibdata = doc.bibdata
          return "" unless bibdata

          render_liquid("cover.html.liquid", cover_assigns(doc, bibdata))
        end

        private

        def cover_assigns(doc, bibdata)
          labels = cover_labels
          {
            "publisher_logos" => publisher_logos_html(doc) || [],
            "cover" => bibdata,
            "organization" => labels["international_telecommunication_union"],
            **cover_identity_assigns(doc, bibdata, labels),
            **cover_series_assigns(bibdata),
            **cover_meeting_assigns(bibdata),
            **cover_heading_assigns(bibdata),
            "stage" => cover_status_text(bibdata),
          }
        end

        def cover_identity_assigns(doc, bibdata, labels)
          ext = safe_attr(bibdata, :ext)
          number = safe_attr(ext, :structuredidentifier)
          bureau = cover_text(safe_attr(number, :bureau))
          doctype = cover_localized(safe_attr(ext, :doctype_element))
          if doctype&.match?(/\Arecommendation.annex\z/i)
            doctype = "Recommendation"
          end
          {
            "bureau" => bureau,
            "bureau_name" => cover_bureau_name(bibdata, bureau, labels),
            "type_line" => doctype && "#{labels['ITU']} #{doctype}",
            "number_type" => (doctype unless doctype == "Recommendation"),
            "recommendation_number" =>
              cover_identifier(bibdata, "ITU-Recommendation"),
            "temporary_number" =>
              cover_identifier(bibdata, "ITU-TemporaryDocument"),
            "provisional_number" =>
              cover_identifier(bibdata, "ITU-provisional"),
            "date" => cover_month_year(bibdata),
            "annex" => cover_annex_line(doc, bibdata, number, labels),
            "amendment" => cover_supplement_line(bibdata, number, :amendment,
                                                 labels),
            "corrigendum" => cover_supplement_line(bibdata, number,
                                                   :corrigendum, labels),
          }
        end

        def cover_series_assigns(bibdata)
          series = %w[main secondary tertiary].to_h do |type|
            entry = Array(safe_attr(bibdata, :series))
                    .find { |s| safe_attr(s, :type) == type }
            [type, cover_localized(safe_attr(entry, :title))]
          end
          {
            "series" => series["main"],
            "subseries" =>
              series.values_at("secondary", "tertiary").compact.join(" — "),
          }
        end

        def cover_meeting_assigns(bibdata)
          ext = safe_attr(bibdata, :ext)
          place = cover_text(safe_attr(ext, :meeting_place))
          date = cover_meeting_date(safe_attr(ext, :meeting_date),
                                    safe_attr(ext, :doctype_element))
          {
            "meeting" =>
              cover_text(safe_attr(safe_attr(ext, :meeting), :text))&.upcase,
            "meeting_place_date" => [place, date].compact.join(", "),
          }
        end

        def cover_heading_assigns(bibdata)
          title = cover_title(bibdata, "en")
          title_fr = cover_title(bibdata, "fr")
          title ||= cover_title_fallback(bibdata) unless title_fr
          {
            "title" => title,
            "title_fr" => (title_fr unless title_fr.to_s.empty?),
            "resolution" => cover_typed_title(bibdata, "resolution"),
            "resolution_place_date" =>
              cover_typed_title(bibdata, "resolution-placedate"),
            "collection" => cover_typed_title(bibdata, "collection"),
            "subtitle" => cover_typed_title(bibdata, "subtitle"),
            "position_title" => cover_typed_title(bibdata, "position-sp"),
          }
        end

        def cover_labels
          script = language == "zh" ? "Hans" : "Latn"
          @cover_labels ||= IsoDoc::Itu::I18n.new(language, script).get
        end

        def cover_text(value)
          text = cover_date_text(value).to_s.strip
          text unless text.empty?
        end

        # The entry in the document language, else the first with text
        def cover_localized(entries)
          entries = Array(entries)
          entry = entries.find { |e| safe_attr(e, :language) == language } ||
                  entries.find { |e| cover_text(e) }
          cover_text(entry)
        end

        def cover_typed_title(bibdata, type)
          titles = safe_attr(safe_attr(bibdata, :titles), :items)
          cover_localized(Array(titles).select { |t| t._type == type })
        end

        def cover_identifier(bibdata, type)
          id = Array(safe_attr(bibdata, :doc_identifier))
               .find { |d| safe_attr(d, :type) == type }
          cover_text(safe_attr(id, :value))
        end

        def cover_bureau_name(bibdata, bureau, labels)
          sector = cover_subdivision(bibdata, "Sector")
          return sector if sector

          key = BUREAUX[bureau]
          key && labels[key].to_s.gsub("<br/>", " ")
        end

        def cover_subdivision(bibdata, type)
          Array(safe_attr(bibdata, :contributor)).each do |c|
            org = safe_attr(c, :organization)
            Array(safe_attr(org, :subdivision)).each do |sub|
              next unless safe_attr(sub, :type) == type

              name = cover_subdivision_name(sub)
              return name if name
            end
          end
          nil
        end

        # metanorma has this after 3.6.30. It is repeated here so that the
        # cover also renders with the older releases the gemspec allows.
        def cover_subdivision_name(subdivision)
          Array(safe_attr(subdivision, :name)).each do |name|
            text = cover_date_text(name) ||
              Array(safe_attr(name, :content)).join
            return text.strip unless text.strip.empty?
          end
          nil
        end

        # "01/2019", as the native cover dates a publication
        def cover_month_year(bibdata)
          date = Array(safe_attr(bibdata, :date)).find do |d|
            safe_attr(d, :type) == "published" && !safe_attr(d, :format)
          end
          on = cover_text(safe_attr(date, :on))
          on&.sub(/\A(\d{4})-(\d\d).*\z/, '\2/\1')
        end

        def cover_annex_line(doc, bibdata, number, labels)
          id = cover_text(safe_attr(number, :annexid))
          title = cover_typed_title(bibdata, "annex")
          obligation = safe_attr(Array(safe_attr(doc, :annex)).first,
                                 :obligation)
          label = labels[obligation == "informative" ? "appendix" : "annex"]
          [id && "#{label} #{id}", title].compact.join(": ")
        end

        # "Amendment 1: its title". Presentation XML repeats the number
        # with its localized label already on it.
        def cover_supplement_line(bibdata, number, kind, labels)
          id = Array(safe_attr(number, kind)).last.to_s.strip
          id = "#{labels[kind.to_s]} #{id}" if id.match?(/\A\d+\z/)
          [(id unless id.empty?), cover_typed_title(bibdata, kind.to_s)]
            .compact.join(": ")
        end

        # Resolutions write the meeting days out ("25 October 2016"),
        # other documents abbreviate the month.
        def cover_meeting_date(meeting_date, doctype)
          resolution = Array(doctype).any? { |d| cover_text(d) == "resolution" }
          format = resolution ? "%-d %B %Y" : "%d %b %Y"
          days = %i[on from to].filter_map do |key|
            day = cover_text(safe_attr(meeting_date, key))
            day && IsoDoc::ExtendedDateFormatter.format_iso_date(
              day, lang: language, full: format
            )
          end
          cover_date_range(days)
        end

        # The native cover states a shared year, and month, only once:
        # "25 October – 3 November 2016", "25–27 October 2016".
        def cover_date_range(days)
          return days.first if days.size < 2

          first, last = days.map { |day| day.split(" ", 2) }
          return "#{first[0]}–#{days.last}" if first[1] == last[1]

          year = days.last[/ \d{4}\z/]
          "#{days.first.delete_suffix(year.to_s)} – #{days.last}"
        end

        # "in-force-prepublished" reads "In Force Prepublished"; a numeric
        # draft stage keeps the "<abbr> stage" wording.
        def cover_status_text(bibdata)
          if cover_draft_stage?(bibdata)
            abbr = cover_text(safe_attr(bibdata, :cover_stage_abbreviation))
            return abbr ? "#{abbr} stage" : extract_stage(bibdata)
          end

          stage = Array(safe_attr(safe_attr(bibdata, :status), :stage)).first
          cover_text(stage)&.split(/[-_\s]+/)&.map(&:capitalize)&.join(" ")
        end
      end
    end
  end
end
