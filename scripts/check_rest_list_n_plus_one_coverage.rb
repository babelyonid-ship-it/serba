#!/usr/bin/env ruby
# frozen_string_literal: true

# Lists the paginated REST list routes that no 'a REST list endpoint without N+1 queries'
# example tests, and rebuilds spec/support/rest_list_n_plus_one_untested_routes.yml.
# See https://docs.gitlab.com/development/api_styleguide/#verifying-with-tests

require 'optparse'
require 'yaml'

module CheckRestListNPlusOneCoverage
  ROOT = File.expand_path('..', __dir__)
  OPENAPI_PATH = File.join(ROOT, 'doc/api/openapi/openapi_v3.yaml')
  UNTESTED_PATH = File.join(ROOT, 'spec/support/rest_list_n_plus_one_untested_routes.yml')
  HEADER = <<~YAML
    # Paginated REST list routes with no 'a REST list endpoint without N+1 queries' example.
    # Remove a route once a spec tests it with the shared example.
  YAML

  def self.run(argv, openapi_path: OPENAPI_PATH, untested_path: UNTESTED_PATH, out: $stdout)
    output = untested_path
    dirs = OptionParser.new do |opts|
      opts.banner = "Usage: #{$PROGRAM_NAME} <folder with downloaded rspec/ artifacts> [options]"
      opts.on('--output PATH', 'Where to write the list (default: the list itself)') { |path| output = path }
    end.parse(argv)

    files = dirs.flat_map { |dir| Dir.glob(File.join(dir, '**/rest_list_n_plus_one_routes/*.txt')) }
    abort 'No reports found.' if files.empty?

    tested = files.flat_map { |file| File.readlines(file, chomp: true) }.map { |route| normalize(route) }
    untested = list_routes(openapi_path) - tested
    current = YAML.safe_load_file(untested_path) || []
    now_tested = current - untested
    new_untested = untested - current

    now_tested.each { |route| out.puts "Now tested, or no longer a list: #{route}" }
    new_untested.each { |route| out.puts "Untested: #{route}" }

    File.write(output, HEADER + untested.sort.to_yaml)
    out.puts "#{now_tested.size} can be removed, #{new_untested.size} untested. Wrote #{output}"
  end

  # @note A route counts as a list when its GET 200 response is an array and it takes a `per_page` parameter.
  def self.list_routes(openapi_path)
    spec = YAML.safe_load_file(openapi_path)
    resolve = ->(node) { node['$ref'] ? spec.dig(*node['$ref'].delete_prefix('#/').split('/')) : node }

    spec['paths'].filter_map do |path, operations|
      get = operations['get']
      next unless get

      schema = resolve.call(get.dig('responses', '200', 'content')&.values&.first&.fetch('schema', nil) || {})
      paginated = (get['parameters'] || []).any? { |param| resolve.call(param)['name'] == 'per_page' }
      normalize("GET #{path}") if schema['type'] == 'array' && paginated
    end.uniq
  end

  # @note Grape writes `/api/:version/groups/:id/(-/)epics`, the OpenAPI spec `/api/v4/groups/{id}/-/epics`.
  def self.normalize(route)
    route.sub('/api/v4/', '/api/:version/').gsub(/\{(\w+)\}/, ':\1').gsub(%r{\(-/\)|-/}, '')
  end
end

CheckRestListNPlusOneCoverage.run(ARGV) if $PROGRAM_NAME == __FILE__
