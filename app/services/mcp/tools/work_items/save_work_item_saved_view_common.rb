# frozen_string_literal: true

module Mcp
  module Tools
    module WorkItems
      # Doesn't include SaveWorkItemCommon: its process_result expects a workItem
      # payload, so `super` would reject every saved view response.
      module SaveWorkItemSavedViewCommon
        # Groups of filters, compared key by key. Other object filters can come back in a
        # different shape, so only their presence is compared.
        FILTER_GROUPS = %w[not or hierarchyFilters].freeze

        private

        def filters_input
          return unless params.key?(:filters)

          params[:filters].to_h.deep_transform_keys { |key| key.to_s.camelize(:lower) }
        end

        def process_result(result)
          if resource_access_denied?(result)
            return ::Mcp::Tools::Base::Response.error(
              'Saved view or namespace not found: it does not exist or you do not have access to it.',
              reason: ::Mcp::Tools::Base::Response::Reason::UNAUTHORIZED
            )
          end

          processed = super
          return processed if processed[:isError]

          saved_view = processed[:structuredContent]['savedView']
          # A token that can create but not read saved views gets a nil savedView after the
          # write has run. Report the success so the agent doesn't retry and create a duplicate.
          return mutation_response_without_details('Operation returned no data', retry_warning: true) unless saved_view

          saved_view['id'] = ::GlobalID.parse(saved_view['id']).model_id.to_i
          api_warnings = Array(saved_view['filterWarnings'])
          saved_view['filterWarnings'] = api_warnings + dropped_filter_warnings(saved_view, api_warnings)

          formatted_content = [{ type: 'text', text: Gitlab::Json.dump(saved_view) }]
          ::Mcp::Tools::Base::Response.success(formatted_content, saved_view)
        end

        # @note The filter normalizer drops values that match nothing, such as an unknown
        #   label, and filterWarnings only covers stored values that stop resolving later.
        def dropped_filter_warnings(saved_view, api_warnings)
          return [] unless params.key?(:filters)

          warned = api_warnings.map { |warning| comparable_field(warning['field']) }
          dropped = dropped_filter_fields(filters_input, saved_view['filters'].to_h)
          dropped.reject { |field, _| warned.include?(comparable_field(field)) }.map do |field, partial|
            message = if partial
                        'Some values matched nothing, so only the matching values were saved.'
                      else
                        'No matching value found, so this filter was not saved.'
                      end

            { 'field' => field, 'message' => message }
          end
        end

        def dropped_filter_fields(sent, saved, prefix = nil)
          sent.flat_map do |key, value|
            next [] if value.nil? || (value.respond_to?(:empty?) && value.empty?)

            field = [prefix, key].compact.join('.')
            kept = saved[key]
            next dropped_filter_fields(value, kept.to_h, field) if FILTER_GROUPS.include?(key)
            next [[field, false]] if kept.nil? || (kept.respond_to?(:empty?) && kept.empty?)
            next [] if value.is_a?(Hash)

            partial = Array(kept).size < distinct_count(key, value) || option_count(kept) < option_count(value)
            partial ? [[field, true]] : []
          end
        end

        def option_count(entries)
          Array(entries).sum do |entry|
            next 0 unless entry.is_a?(Hash)

            options = Array(entry['selectedOptionIds'] || entry['selectedOptionValues'])
            options.map { |option| option.to_s.downcase }.uniq.size
          end
        end

        # @note Usernames match without case, labels match with case.
        def distinct_count(key, values)
          values = Array(values)
          values = values.map { |value| value.to_s.downcase } if key.to_s.downcase.include?('username')
          values.uniq.size
        end

        # @note API warnings name fields like not_parent_ids, and this tool like not.parentIds.
        #   Hierarchy warnings leave out the group, so hierarchyFilters.parentIds is parent_ids.
        def comparable_field(field)
          field.to_s.delete_prefix('hierarchyFilters.').delete('_.').downcase
        end
      end
    end
  end
end
