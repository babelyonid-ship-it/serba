# frozen_string_literal: true

module Tasks
  module Gitlab
    module Permissions
      module Graphql
        # Fails when a type, mutation or field checks a different set of permissions for
        # granular tokens (`authorize_granular_token`) than for users (`authorize`).
        # Entry points that authorize users only in code are not compared.
        class PermissionMatchTask < ::Tasks::Gitlab::Permissions::BaseValidateTask
          include SchemaDirectives

          TODO_FILE = Rails.root.join('config/authz/graphql/permission_mismatch_todo.txt')

          def initialize
            @violations = { permission_mismatch: [] }
          end

          private

          attr_reader :violations

          def validate!
            mismatches.each do |entry, mismatch|
              violations[:permission_mismatch] << mismatch unless load_todo_entries.include?(entry)
            end

            super
          end

          def current_todo_entries
            mismatches.keys.to_set
          end

          def mismatches
            @mismatches ||= {}.tap do |found|
              each_entry_point do |item, token_permissions, user_permissions|
                next if token_permissions.empty? || user_permissions.empty?
                next if token_permissions == user_permissions

                found["#{item[:kind]}:#{item[:name]}"] = item.merge(token_permissions:, user_permissions:)
              end
            end
          end

          def each_entry_point
            each_type_with_directives do |item, directives|
              type = GitlabSchema.types[item[:name]]
              yield item, token_permissions(directives), normalize(type.try(:authorize))
            end

            GitlabSchema.types['Mutation'].fields.each do |field_name, field|
              resolver = resolve_mutation_class(field)
              next unless resolver

              item = { kind: 'mutation', name: mutation_name_for(field_name, resolver),
                       source: class_source_path(resolver) }
              yield item, token_permissions(find_mutation_directives(field, resolver)),
                normalize(resolver.required_permissions)
            end

            each_field_with_directives do |item, field, directives|
              yield item, token_permissions(directives),
                normalize(field.instance_variable_get(:@authorize)) | resolver_permissions(field)
            end
          end

          def each_field_with_directives
            GitlabSchema.types.each do |type_name, type|
              next if type_name == 'Mutation'
              next unless type.respond_to?(:fields)

              type.fields.each do |field_name, field|
                next unless field.respond_to?(:directives) && field.instance_variable_defined?(:@authorize)

                directives = granular_directives(field)
                next if directives.empty?

                yield({ kind: 'field', name: "#{type_name}.#{field_name}", source: class_source_path(type) },
                  field, directives)
              end
            end
          end

          def resolver_permissions(field)
            resolver = field.try(:resolver)
            return Set.new unless resolver.respond_to?(:required_permissions)

            normalize(resolver.required_permissions)
          end

          def token_permissions(directives)
            normalize(
              directives
                .reject { |directive| directive.arguments[:skip_reason].present? }
                .flat_map { |directive| Array(directive.arguments[:permissions]) }
            )
          end

          def normalize(permissions)
            Array(permissions).flatten.map { |permission| permission.to_s.downcase.to_sym }.to_set
          end

          def format_all_errors
            out = "#{error_messages[:permission_mismatch]}\n\n"

            violations[:permission_mismatch].each do |v|
              out += "  - [#{v[:kind]}] #{v[:name]} (#{v[:source]})\n"
              out += "      Token permissions: #{v[:token_permissions].sort.join(', ')}\n"
              out += "      User permissions: #{v[:user_permissions].sort.join(', ')}\n"
            end

            "#{out}\n"
          end

          def error_messages
            {
              permission_mismatch: <<~MSG.chomp
                The following GraphQL types/mutations/fields check different permissions for granular tokens
                (`authorize_granular_token`) and for users (`authorize`). Check the same permissions for both.
                #{graphql_implementation_guide_link(anchor: 'check-the-same-permission-for-users')}
              MSG
            }
          end

          def todo_file_label
            'GraphQL permission mismatch'
          end

          def print_success_message
            puts "GraphQL token and user permissions match"
          end
        end
      end
    end
  end
end
