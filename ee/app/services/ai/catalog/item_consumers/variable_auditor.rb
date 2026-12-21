# frozen_string_literal: true

module Ai
  module Catalog
    module ItemConsumers
      # Records one audit event for each flow variable that an item consumer update creates,
      # changes or deletes. Values are never recorded.
      class VariableAuditor
        AUDITED_COLUMNS = %w[key value masked].freeze

        attr_reader :changes

        # @note Build it before the update: the changes are read from the rows as they were before the save.
        def initialize(item_consumer, current_user, variables_attributes)
          @item_consumer = item_consumer
          @current_user = current_user
          @changes = build_changes(variables_attributes)
        end

        def audit
          changes.each { |change| audit_change(change) }
        end

        private

        attr_reader :item_consumer, :current_user

        def build_changes(variables_attributes)
          existing = item_consumer.variables.index_by(&:id)

          Array(variables_attributes).filter_map do |attrs|
            attrs = attrs.to_h.stringify_keys
            attrs['key'] = stored_key(attrs['key']) if attrs.key?('key')
            variable = existing[attrs['id'].to_i] if attrs['id']
            destroy = ActiveModel::Type::Boolean.new.cast(attrs['_destroy'])
            next if new_variable_skipped_by_destroy?(variable, destroy)

            if variable.nil?
              { action: :created, key: attrs['key'], masked: attrs.fetch('masked', true), changed: [] }
            elsif destroy
              { action: :deleted, key: variable.key, masked: variable.masked?, changed: [] }
            else
              changed = changed_columns(variable, attrs)
              next if changed.empty?

              {
                action: :updated, key: variable.key, masked: attrs.fetch('masked', variable.masked?), changed: changed,
                new_key: (attrs['key'] if changed.include?('key'))
              }
            end
          end
        end

        def stored_key(key)
          key.is_a?(String) ? key.strip : key
        end

        def new_variable_skipped_by_destroy?(variable, destroy)
          variable.nil? && destroy
        end

        def changed_columns(variable, attrs)
          AUDITED_COLUMNS.select do |column|
            next false unless attrs.key?(column)

            column == 'value' || attrs[column] != variable[column]
          end
        end

        def audit_change(change)
          ::Gitlab::Audit::Auditor.audit(
            name: "ai_catalog_item_consumer_variable_#{change[:action]}",
            author: current_user,
            scope: item_consumer.project,
            target: item_consumer.item,
            target_details: change[:key],
            message: message(change),
            additional_details: {
              key: change[:key], new_key: change[:new_key], masked: change[:masked], changed: change[:changed]
            }.compact
          )
        end

        def message(change)
          flow = item_consumer.item.name
          key = change[:key]

          case change[:action]
          when :created then "Added variable #{key} to #{flow}"
          when :deleted then "Removed variable #{key} from #{flow}"
          else
            renamed = " (renamed to #{change[:new_key]})" if change[:new_key]
            "Changed #{change[:changed].join(', ')} of variable #{key}#{renamed} in #{flow}"
          end
        end
      end
    end
  end
end
