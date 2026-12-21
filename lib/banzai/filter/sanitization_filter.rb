# frozen_string_literal: true

module Banzai
  module Filter
    # Sanitize HTML produced by Markdown.
    #
    # Extends Banzai::Filter::BaseSanitizationFilter with specific rules.
    class SanitizationFilter < Banzai::Filter::BaseSanitizationFilter
      # Styles used by Markdown for table alignment
      TABLE_ALIGNMENT_PATTERN = /text-align: (?<alignment>center|left|right)/
      STYLE_DIMENSION_PATTERN = %r{
        \A\s*
        (?<prop>width|height)\s*:\s*
        (?<val>(?:\d{1,4}(?:\.\d+)?|\.\d+)(?:%|px|em|ex|rem|cm|mm|in|pt|pc)?|auto)\s*
        \z
      }ix
      TABLE_COLUMN_WIDTH_PATTERN = /\Awidth: ?(?<width>\d{1,4})ch;?\z/
      ALLOWED_IDIFF_CLASSES = %w[idiff left right deletion addition].freeze
      IMG_CLASSES = {
        'float-right' => 'glfm-float-right',
        'float-left' => 'glfm-float-left',
        'float-none' => 'glfm-float-none',
        'glfm-float-right' => 'glfm-float-right',
        'glfm-float-left' => 'glfm-float-left',
        'glfm-float-none' => 'glfm-float-none'
      }.freeze
      RST_IMG_CLASSES = IMG_CLASSES.merge(
        'align-center' => 'align-center',
        'align-left' => 'glfm-float-left',
        'align-right' => 'glfm-float-right'
      ).freeze
      ALLOWED_DIV_CLASSES = %w[figure align-center align-left align-right].freeze
      ALLOWED_FIGURE_CLASSES = %w[figure align-center align-left align-right].freeze
      ALLOWED_P_CLASSES = %w[caption align-center align-left align-right].freeze
      MARKDOWN_ALERT_CLASSES = [
        'markdown-alert markdown-alert-note',
        'markdown-alert markdown-alert-tip',
        'markdown-alert markdown-alert-important',
        'markdown-alert markdown-alert-warning',
        'markdown-alert markdown-alert-caution'
      ].freeze
      IMG_CONTROLSLIST = 'nodownload'
      USER_CONTENT_ID_NODE_NAMES = %w[h1 h2 h3 h4 h5 h6 dt].freeze
      TASK_LIST_ITEM_CHECKBOX_PARENTS = %w[li td th].freeze
      JSON_TABLE_FIELD_KEYS = Set.new(%w[key label sortable]).freeze

      def customize_allowlist(allowlist)
        allowlist[:allow_comments] = context[:allow_comments]

        allow_table_alignment(allowlist)
        allow_table_column_widths(allowlist)
        allow_json_table_attributes(allowlist)
        allow_sourcepos_and_escaped_char(allowlist)
        allow_id_attributes(allowlist)
        allow_class_attributes(allowlist)
        allow_image_dimensions(allowlist) if context[:allow_image_dimensions]
        allow_section_footnotes(allowlist)
        allow_anchor_data_heading_content(allowlist)
        allow_tasklists(allowlist)
        allow_image_attributes(allowlist)

        allowlist
      end

      private

      def allow_table_alignment(allowlist)
        # Allow table alignment; we allow specific text-align values in a transformer below
        allowlist[:attributes]['th'] = %w[style]
        allowlist[:attributes]['td'] = %w[style]
        allowlist[:css] = { properties: ['text-align'] }

        # Remove any `style` properties not required for table alignment
        allowlist[:transformers].push(self.class.method(:remove_unsafe_table_style))
      end

      def allow_table_column_widths(allowlist)
        allowlist[:elements].push('colgroup', 'col')
        allowlist[:attributes]['col'] = %w[style]
        allowlist[:css][:properties].push('width')
        allowlist[:transformers].push(self.class.method(:remove_unsafe_column_style))
      end

      def allow_image_dimensions(allowlist)
        (allowlist[:attributes]['img'] ||= []).push('style')
        (allowlist[:attributes]['figure'] ||= []).push('style')
        (allowlist[:attributes]['div'] ||= []).push('style')
        allowlist[:css][:properties] |= %w[width height]

        # Run before `remove_unsafe_classes` so `remove_figure_class?` and `remove_div_class?` see original classes
        allowlist[:transformers].unshift(self.class.method(:remove_unsafe_image_style))
      end

      def allow_json_table_attributes(allowlist)
        # Allow json table attributes
        allowlist[:attributes]['table'] = %w[data-table-fields data-table-filter data-table-markdown]
        allowlist[:transformers].push(self.class.method(:filter_json_table_fields))
      end

      def allow_sourcepos_and_escaped_char(allowlist)
        # Allow the 'data-sourcepos' from CommonMark on all elements
        allowlist[:attributes][:all].push('data-sourcepos')
        allowlist[:attributes][:all].push('data-escaped-char')
      end

      def allow_id_attributes(allowlist)
        # Allow `id` in <a> and <li> elements for footnotes and <h1>~<h6> elements for
        # header/description term anchors.
        # Remove any `id` properties not matching these patterns via transformer
        allowlist[:attributes]['a'].push('id')
        (["li"] + USER_CONTENT_ID_NODE_NAMES).each do |tag|
          allowlist[:attributes][tag] = %w[id]
        end
        allowlist[:transformers].push(self.class.method(:remove_id_attributes))
      end

      def allow_class_attributes(allowlist)
        # Remove any `class` property not required for these elements via transformer
        allowlist[:attributes]['a'].push('class')
        allowlist[:attributes]['div'] = %w[class]
        allowlist[:attributes]['p'] = %w[class]
        allowlist[:attributes]['span'].push('class')
        allowlist[:attributes]['code'].push('class')
        allowlist[:attributes]['ul'] = %w[class]
        allowlist[:attributes]['ol'] = %w[class]
        allowlist[:attributes]['li'].push('class')
        allowlist[:attributes]['th'].push('class')
        allowlist[:attributes]['td'].push('class')
        allowlist[:attributes]['img'].push('class')
        allowlist[:attributes]['input'] = %w[class]

        if context[:allow_image_dimensions]
          allowlist[:attributes]['figure'] = %w[class]
          allowlist[:transformers].push(self.class.method(:remove_unsafe_rst_classes))
        else
          allowlist[:transformers].push(self.class.method(:remove_unsafe_classes))
        end
      end

      def allow_section_footnotes(allowlist)
        # Allow section elements with data-footnotes attribute and footnote-related anchors
        allowlist[:elements].push('section')
        allowlist[:attributes]['section'] = %w[data-footnotes]
        allowlist[:attributes]['a'].push('data-footnote-ref', 'data-footnote-backref', 'data-footnote-backref-idx')
      end

      def allow_anchor_data_heading_content(allowlist)
        allowlist[:attributes]['a'].push('data-heading-content')
      end

      def allow_tasklists(allowlist)
        allowlist[:elements].push('input')
        allowlist[:attributes]['input'].push('data-inapplicable')
        allowlist[:attributes]['input'].push('data-indeterminate')
        allowlist[:attributes]['input'].push('data-checkbox-sourcepos')
        allowlist[:transformers].push(self.class.method(:remove_non_tasklist_inputs))
      end

      def allow_image_attributes(allowlist)
        allowlist[:attributes]['img'].push('controlslist')
        allowlist[:transformers].push(self.class.method(:remove_unsafe_controlslist))
      end

      class << self
        def remove_unsafe_table_style(env)
          node = env[:node]

          return unless node.name == 'th' || node.name == 'td'
          return unless node.has_attribute?('style')

          if node['style'] =~ TABLE_ALIGNMENT_PATTERN
            node['style'] = "text-align: #{$~[:alignment]}"
          else
            node.remove_attribute('style')
          end
        end

        def remove_unsafe_column_style(env)
          node = env[:node]

          return unless node.name == 'col'

          if node['style'] =~ TABLE_COLUMN_WIDTH_PATTERN
            node['style'] = "width: #{$~[:width]}ch"
          else
            node.remove_attribute('style')
          end
        end

        def remove_unsafe_image_style(env)
          node = env[:node]

          return unless node.has_attribute?('style')

          case node.name
          when 'img'
            clean_dimension_style(node)
          when 'figure'
            remove_figure_class?(node) ? node.remove_attribute('style') : clean_dimension_style(node)
          when 'div'
            if node['class']&.split&.include?('figure') && !remove_div_class?(node, allow_rst_classes: true)
              clean_dimension_style(node)
            else
              node.remove_attribute('style')
            end
          end
        end

        def clean_dimension_style(node)
          matches = node['style'].split(';').filter_map do |decl|
            STYLE_DIMENSION_PATTERN.match(decl.strip)
          end

          if matches.present?
            node['style'] = matches.map(&:to_s).join('; ')
          else
            node.remove_attribute('style')
          end
        end

        # @note Sanitize calls transformers with `**env`, so do not add keyword or default arguments.
        def remove_unsafe_classes(env)
          filter_unsafe_classes(env, allow_rst_classes: false)
        end

        def remove_unsafe_rst_classes(env)
          filter_unsafe_classes(env, allow_rst_classes: true)
        end

        def filter_unsafe_classes(env, allow_rst_classes:) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity -- dispatch method.
          node = env[:node]

          return unless node.has_attribute?('class')

          case node.name
          when 'a'
            node.remove_attribute('class') if remove_link_class?(node)
          when 'div'
            node.remove_attribute('class') if remove_div_class?(node, allow_rst_classes: allow_rst_classes)
          when 'figure'
            node.remove_attribute('class') if remove_figure_class?(node)
          when 'p'
            node.remove_attribute('class') if remove_p_class?(node, allow_rst_classes: allow_rst_classes)
          when 'span'
            node.remove_attribute('class') if remove_span_class?(node)
          when 'code'
            node.remove_attribute('class') if remove_code_class?(node)
          when 'ul', 'ol'
            node.remove_attribute('class') if remove_ul_ol_class?(node)
          when 'li'
            node.remove_attribute('class') if remove_li_class?(node)
          when 'th', 'td'
            node.remove_attribute('class') if remove_th_td_class?(node)
          when 'img'
            normalize_img_classes(node, allow_rst_classes: allow_rst_classes)
          when 'input'
            node.remove_attribute('class') if remove_input_class?(node)
          end
        end

        def remove_link_class?(node)
          node['class'] != 'anchor'
        end

        def remove_div_class?(node, allow_rst_classes: false)
          return false if MARKDOWN_ALERT_CLASSES.include?(node['class'])
          return true unless allow_rst_classes

          classes = node['class'].split
          classes.empty? || (classes - ALLOWED_DIV_CLASSES).present?
        end

        def remove_figure_class?(node)
          return false unless node.has_attribute?('class')

          classes = node['class'].split
          classes.empty? || (classes - ALLOWED_FIGURE_CLASSES).present?
        end

        def remove_p_class?(node, allow_rst_classes: false)
          return false if node['class'] == 'markdown-alert-title'
          return true unless allow_rst_classes

          classes = node['class'].split
          classes.empty? || (classes - ALLOWED_P_CLASSES).present?
        end

        def remove_span_class?(node)
          return true unless node['class'].include?('idiff')

          (node['class'].split - ALLOWED_IDIFF_CLASSES).present?
        end

        def remove_code_class?(node)
          node['class'] != 'idiff'
        end

        def remove_ul_ol_class?(node)
          node['class'] != 'task-list'
        end

        def remove_li_class?(node)
          node['class'] != 'task-list-item' &&
            node['class'] != 'inapplicable task-list-item'
        end

        def remove_th_td_class?(node)
          node['class'] != 'task-table-item'
        end

        def normalize_img_classes(node, allow_rst_classes: false)
          allowed_classes = allow_rst_classes ? RST_IMG_CLASSES : IMG_CLASSES
          classes = node.classes.filter_map { |name| allowed_classes[name] }.uniq

          if classes.empty?
            node.remove_attribute('class')
          else
            node['class'] = classes.join(' ')
          end
        end

        def remove_input_class?(node)
          node['class'] != 'task-list-item-checkbox'
        end

        def remove_unsafe_controlslist(env)
          node = env[:node]
          return unless node.has_attribute?('controlslist')

          node.remove_attribute('controlslist') unless node['controlslist'] == IMG_CONTROLSLIST
        end

        def remove_id_attributes(env)
          node = env[:node]
          return unless node.has_attribute?('id')

          id = node['id']

          case node.name
          when 'a'
            # footnote ids should not be removed
            return if id.start_with?(Banzai::Filter::FootnoteFilter::FOOTNOTE_LINK_ID_PREFIX)
          when 'li'
            # footnote ids should not be removed
            return if id.start_with?(Banzai::Filter::FootnoteFilter::FOOTNOTE_ID_PREFIX)
          when *USER_CONTENT_ID_NODE_NAMES
            # headers/description terms with generated anchors should not be removed
            return if id.start_with?(Banzai::Renderer::USER_CONTENT_ID_PREFIX)
          else
            return
          end

          node.remove_attribute('id')
        end

        def remove_non_tasklist_inputs(env)
          node = env[:node]

          return unless node.name == 'input'

          if node['type'] == 'checkbox' && node['class'] == 'task-list-item-checkbox' &&
              TASK_LIST_ITEM_CHECKBOX_PARENTS.include?(node.parent.name)
            return
          end

          node.remove
        end

        def filter_json_table_fields(env)
          node = env[:node]
          return unless node.has_attribute?('data-table-fields')

          fields = begin
            Gitlab::Json.safe_parse(node['data-table-fields'])
          rescue JSON::ParserError
            nil
          end

          if fields && fields.is_a?(Array) && fields.all?(Hash)
            fields.each do |field|
              field.slice!(*JSON_TABLE_FIELD_KEYS)
            end
            node['data-table-fields'] = fields.to_json
          else
            node.remove_attribute('data-table-fields')
          end
        end
      end
    end
  end
end

Banzai::Filter::SanitizationFilter.prepend_mod_with('Banzai::Filter::SanitizationFilter')
