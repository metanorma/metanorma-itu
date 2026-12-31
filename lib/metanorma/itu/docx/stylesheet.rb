# frozen_string_literal: true

require "liquid"

module Metanorma
  module Itu
    module Docx
      # Reads the paragraph styles, list definitions and page rules of the
      # legacy ITU Word stylesheets (html/wordstyle.scss, html/itu.scss), so
      # the DOCX follows ITU's Word design from one source. The stylesheets
      # are read, never changed.
      class Stylesheet
        # Word's built-in styles keep their Word style id and name.
        BUILTIN = {
          "MsoNormal" => %w[Normal Normal],
          "MsoHeader" => %w[Header header],
          "MsoFooter" => %w[Footer footer],
          "MsoFootnoteText" => ["FootnoteText", "footnote text"],
          "MsoCaption" => %w[Caption caption],
          "MsoBodyText" => ["BodyText", "Body Text"],
          "MsoTitle" => %w[Title Title],
        }.freeze
        LIST = /\A@list\s+l(\d+):level(\d)/
        PAGE = /\A@page\s+([A-Za-z0-9]+)\z/

        attr_reader :styles, :lists, :pages

        # +paths+ are read in order, later rules overriding earlier ones.
        # +variables+ are the SCSS variables (fonts and sizes); +liquid+ the
        # values the stylesheets' Liquid conditions test (the doctype), as
        # the legacy converter filled them.
        def initialize(paths, variables, liquid = {})
          @styles = {}
          @lists = Hash.new { |h, k| h[k] = {} }
          @pages = Hash.new { |h, k| h[k] = [] }
          paths.each do |path|
            read(File.read(path, encoding: "utf-8"), variables, liquid)
          end
        end

        private

        def read(css, variables, liquid)
          rules(expand(css, variables, liquid)).each do |selector, body|
            read_rule(selector.strip.lines.last.to_s.strip, declarations(body))
          end
        end

        # +css+ without its comments, its Liquid conditions decided and its
        # variables set.
        def expand(css, variables, liquid)
          css = css.gsub(%r{/\*.*?\*/}m, "")
          css = Liquid::Template.parse(css).render(liquid.transform_keys(&:to_s))
          variables.each { |k, v| css = css.gsub(/\$#{k}(?![a-z])/i, v.to_s) }
          css
        end

        # The selector and body of each innermost rule. Split rather than
        # matched: a pattern would backtrack on a long run without braces.
        def rules(css)
          css.split("}", -1)[0...-1].filter_map do |chunk|
            head, brace, body = chunk.rpartition("{")
            selector = head.split("{", -1).last.to_s
            [selector, body] unless brace.empty? || selector.empty?
          end
        end

        def declarations(body)
          body.split(";").each_with_object([]) do |declaration, list|
            key, value = declaration.split(":", 2)
            list << [key.strip, value.strip] if value && !key.strip.empty?
          end
        end

        def read_rule(selector, declarations)
          if (list = selector.match(LIST)) then add_list(list, declarations)
          elsif (page = selector[PAGE, 1]) then @pages[page] += declarations
          elsif (name = style_class(selector))
            add_style(name, declarations)
          end
        end

        def add_list(match, declarations)
          levels = @lists[match[1].to_i]
          depth = match[2].to_i
          levels[depth] = (levels[depth] || []) + declarations
        end

        def style_class(selector)
          first = selector.split(",").first.to_s.strip
          return "h#{$1}" if first =~ /\Ah([1-9])\z/

          first[/\Ap\.([A-Za-z][A-Za-z0-9_-]*)\z/, 1]
        end

        def add_style(css_class, declarations)
          id, name = identity(css_class, declarations.to_h["mso-style-name"])
          style = @styles[id] ||= { name: free_name(name, id),
                                    declarations: [] }
          style[:declarations] += declarations
        end

        # Word keeps one style of each name: the stylesheets give the four
        # zzSTDTitle classes the same one.
        def free_name(name, id)
          @styles.any? { |_, style| style[:name] == name } ? id : name
        end

        def identity(css_class, style_name)
          return BUILTIN[css_class] if BUILTIN[css_class]
          if (level = css_class[/\Ah([1-9])\z/, 1])
            return ["Heading#{level}", "heading #{level}"]
          end
          if (level = css_class[/\AMsoToc([1-9])\z/, 1])
            return ["TOC#{level}", "toc #{level}"]
          end

          name = style_name&.delete('"\\')
          [css_class.delete_prefix("Mso"), name || css_class]
        end
      end
    end
  end
end
