# frozen_string_literal: true

module Gitlab
  module Ci
    module Parsers
      module Coverage
        module Documents
          class JacocoDocument < Nokogiri::XML::SAX::Document
            def initialize(coverage_report, merge_request_file_paths, worktree_paths:)
              @coverage_report = coverage_report
              @path_resolver = JacocoPathResolver.new(merge_request_file_paths, worktree_paths: worktree_paths)

              @group_names = []
              @package_name = nil
              @matched_path = nil
              @parsed_lines = {}
            end

            def error(error)
              raise Jacoco::InvalidXMLError, "XML parsing failed with error: #{error}"
            end

            def start_element(node_name, attrs = [])
              return unless node_name

              node_attrs = attrs.to_h

              case node_name
              when 'group'
                group_names << unixify(node_attrs['name'].to_s)
              when 'package'
                @package_name = unixify(node_attrs['name'].to_s)
              when 'sourcefile'
                @matched_path = path_resolver.resolve(
                  package_name: package_name,
                  sourcefile_name: unixify(node_attrs['name'].to_s),
                  group_names: group_names
                )
                @parsed_lines = {}
              when 'line'
                parse_line(node_attrs)
              end
            end

            def end_element(node_name)
              case node_name
              when 'group'
                group_names.pop
              when 'package'
                @package_name = nil
              when 'sourcefile'
                coverage_report.add_file(matched_path, parsed_lines) if matched_path && parsed_lines.present?
                @matched_path = nil
                @parsed_lines = {}
              end
            end

            private

            attr_reader :coverage_report, :path_resolver, :group_names, :package_name, :matched_path, :parsed_lines

            def parse_line(node_attrs)
              return unless matched_path

              line_nr = node_attrs.fetch('nr').to_i
              covered_instructions = node_attrs.fetch('ci').to_i
              parsed_lines[line_nr] = parsed_lines.fetch(line_nr, 0) + covered_instructions
            rescue KeyError
              raise Jacoco::InvalidLineInformationError, "Line information had invalid attributes"
            end

            def unixify(path)
              path.tr('\\', '/')
            end
          end
        end
      end
    end
  end
end
