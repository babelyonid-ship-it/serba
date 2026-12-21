# frozen_string_literal: true

require 'fast_spec_helper'
require 'tmpdir'
require_relative '../../scripts/check_rest_list_n_plus_one_coverage'

RSpec.describe CheckRestListNPlusOneCoverage, feature_category: :api do
  let(:dir) { Dir.mktmpdir }
  let(:openapi_path) { File.join(dir, 'openapi.yaml') }
  let(:untested_path) { File.join(dir, 'untested.yml') }
  let(:output) { File.join(dir, 'rebuilt.yml') }
  let(:out) { StringIO.new }

  def list(paginated: true)
    params = [paginated ? { '$ref' => '#/components/parameters/per_page' } : { 'name' => 'id' }]
    { 'get' => { 'parameters' => params,
                 'responses' => { '200' => { 'content' => { 'application/json' => { 'schema' => {
                   '$ref' => '#/components/schemas/List'
                 } } } } } } }
  end

  before do
    File.write(openapi_path, {
      'paths' => {
        '/api/v4/projects/{id}/labels' => list,
        '/api/v4/groups/{id}/-/epics' => list,
        '/api/v4/users' => list,
        '/api/v4/version' => list(paginated: false),
        '/api/v4/projects' => { 'post' => list['get'] },
        '/api/v4/metadata' => { 'get' => { 'responses' => { '204' => {} } } }
      },
      'components' => {
        'parameters' => { 'per_page' => { 'name' => 'per_page' } },
        'schemas' => { 'List' => { 'type' => 'array' } }
      }
    }.to_yaml)
    File.write(untested_path, ['GET /api/:version/projects/:id/labels', 'GET /api/:version/users'].to_yaml)

    reports = File.join(dir, 'rspec/rest_list_n_plus_one_routes')
    FileUtils.mkdir_p(reports)
    File.write(File.join(reports, 'job.1.txt'), "GET /api/:version/projects/:id/labels\n")
  end

  after do
    FileUtils.rm_rf(dir)
  end

  it 'writes the untested paginated list routes and prints what changed' do
    described_class.run([dir, '--output', output], openapi_path: openapi_path, untested_path: untested_path, out: out)

    expect(YAML.safe_load_file(output)).to eq(['GET /api/:version/groups/:id/epics', 'GET /api/:version/users'])
    expect(File.read(output)).to start_with(described_class::HEADER)
    expect(out.string).to include(
      'Now tested, or no longer a list: GET /api/:version/projects/:id/labels',
      'Untested: GET /api/:version/groups/:id/epics',
      '1 can be removed, 1 untested.'
    )
  end

  it 'matches the Grape and OpenAPI forms of a route' do
    expect(described_class.normalize('GET /api/:version/groups/:id/(-/)epics'))
      .to eq(described_class.normalize('GET /api/v4/groups/{id}/-/epics'))
  end

  it 'stops when there are no reports' do
    expect { described_class.run([File.join(dir, 'empty')], openapi_path: openapi_path, untested_path: untested_path) }
      .to raise_error(SystemExit)
  end
end
