# frozen_string_literal: true

module Tasks
  module Gitlab
    module Permissions
      module Routes
        # Fails when an endpoint's user checks do not require every `route_setting :authorization` permission.
        # Extra user checks are fine, because endpoints also check other resources they touch.
        # Endpoints whose user checks UserPermissionExtractor cannot read are not compared.
        class PermissionMatchTask < ::Tasks::Gitlab::Permissions::BaseValidateTask
          TODO_FILE = Rails.root.join('config/authz/routes/permission_mismatch_todo.txt')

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
              each_endpoint do |endpoint|
                file, line = endpoint.source.source_location
                checks = extractor.checks_for(file, line)
                next unless checks.found?

                endpoint.routes.each do |route|
                  token_permissions = Array(route.settings.dig(:authorization, :permissions)).to_set(&:to_sym)
                  next if token_permissions.empty? || token_permissions.subset?(checks.required)

                  entry = "#{route.request_method} #{route.origin.delete_prefix('/api/:version')}"
                  mismatch = found[entry] ||= { entry: entry, sources: [] }
                  mismatch[:sources] << {
                    source: "#{relative_path(file)}:#{line}",
                    token_permissions: token_permissions,
                    user_permissions: checks.required
                  }
                end
              end
            end
          end

          def each_endpoint(endpoints = API::API.endpoints, &block)
            endpoints.each do |endpoint|
              if endpoint.respond_to?(:endpoints) && endpoint.endpoints
                each_endpoint(endpoint.endpoints, &block)
              else
                yield endpoint
              end
            end
          end

          def extractor
            @extractor ||= UserPermissionExtractor.new
          end

          def format_all_errors
            out = "#{error_messages[:permission_mismatch]}\n\n"

            violations[:permission_mismatch].each do |v|
              v[:sources].each do |source|
                out += "  - #{v[:entry]} (#{source[:source]})\n"
                out += "      Token permissions: #{source[:token_permissions].sort.join(', ')}\n"
                out += "      User permissions: #{source[:user_permissions].sort.join(', ').presence || 'none'}\n"
              end
            end

            "#{out}\n"
          end

          def error_messages
            {
              permission_mismatch: <<~MSG.chomp
                The following API routes check a permission for granular tokens (`route_setting :authorization`)
                that the endpoint does not check for users (`authorize!`). Check the same permission for both.
                #{implementation_guide_link(anchor: 'check-the-same-permission-for-users')}
              MSG
            }
          end

          def todo_file_label
            'REST permission mismatch'
          end

          def print_success_message
            puts "REST token and user permissions match"
          end
        end
      end
    end
  end
end
