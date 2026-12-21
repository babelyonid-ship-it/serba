# frozen_string_literal: true

require 'fast_spec_helper'
require 'tmpdir'
require_relative '../../../scripts/coverage/file_reads_exporter'

RSpec.describe FileReadsExporter, feature_category: :tooling do
  let(:dir) { Dir.mktmpdir }
  let(:glob) { File.join(dir, '*.tsv') }
  let(:env) do
    {
      'CLICKHOUSE_URL' => 'http://localhost:8123',
      'CLICKHOUSE_DATABASE' => 'code_coverage',
      'CLICKHOUSE_USERNAME' => 'user',
      'GLCI_CLICKHOUSE_METRICS_PASSWORD' => 'secret-pw',
      'CI_PIPELINE_ID' => '42',
      'CI_PROJECT_PATH' => 'gitlab-org/gitlab',
      'CI_COMMIT_SHA' => 'abc123'
    }
  end

  let(:exporter) { described_class.new(glob: glob, env: env) }
  let(:response) { Net::HTTPOK.new('1.1', '200', 'OK') }

  before do
    allow(exporter).to receive(:puts)
    allow(exporter).to receive(:warn)
  end

  after do
    FileUtils.rm_rf(dir)
  end

  def write_tsv(name, rows)
    File.write(File.join(dir, name), rows.map { |r| "#{r.join("\t")}\n" }.join)
  end

  def capture_requests
    requests = []
    allow(Net::HTTP).to receive(:start) do |*, &block|
      http = instance_double(Net::HTTP)
      allow(http).to receive(:request) { |req| (requests << req) && response }
      block.call(http)
    end
    requests
  end

  it 'is a no-op when no files match' do
    expect(Net::HTTP).not_to receive(:start)
    expect(exporter.run).to eq(0)
  end

  it 'inserts rows, dedups boot rows within a call, defaults the sha and deletes the files' do
    write_tsv('a.tsv', [%w[a.yml spec/a_spec.rb read X], %w[boot.yml boot read Y]])
    write_tsv('b.tsv', [%w[boot.yml boot read Y], %w[bad row]])
    requests = capture_requests

    expect(exporter.run).to eq(0)
    expect(requests.size).to eq(1)
    expect(requests.first.body.lines.size).to eq(2)
    expect(requests.first.path).to include('param_sha=abc123')
    expect(Dir.glob(glob)).to be_empty
  end

  it 'flushes a batch once the buffer reaches FLUSH_BYTES' do
    stub_const("#{described_class}::FLUSH_BYTES", 1)
    write_tsv('a.tsv', [%w[a.yml spec/a_spec.rb read X], %w[b.yml spec/a_spec.rb read X]])
    requests = capture_requests

    expect(exporter.run).to eq(0)
    expect(requests.map { |r| r.body.lines.size }).to match_array([1, 1])
  end

  it 'does not send a deduplication token' do
    write_tsv('a.tsv', [%w[a.yml spec/a_spec.rb read X]])
    requests = capture_requests

    exporter.run

    expect(requests.first.path).not_to include('insert_deduplication_token')
  end

  it 'returns 1 with a clear message when files matched but no row is valid' do
    write_tsv('a.tsv', [%w[bad row]])
    expect(Net::HTTP).not_to receive(:start)

    expect(exporter).to receive(:warn).with(a_string_matching(/1 files matched.*nothing was inserted/))
    expect(exporter.run).to eq(1)
  end

  it 'returns 1 on a non-2xx response without printing the password' do
    write_tsv('a.tsv', [%w[a.yml spec/a_spec.rb read X]])
    bad = Net::HTTPInternalServerError.new('1.1', '500', 'err')
    allow(bad).to receive(:body).and_return('boom')
    allow(Net::HTTP).to receive(:start) do |*, &block|
      http = instance_double(Net::HTTP, request: bad)
      block.call(http)
    end

    expect(exporter).to receive(:warn).with(a_string_matching(/HTTP 500/).and(satisfy { |m| m.exclude?('secret-pw') }))
    expect(exporter.run).to eq(1)
  end
end
