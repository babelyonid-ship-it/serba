# frozen_string_literal: true

require 'fast_spec_helper'
require 'tmpdir'
require_relative '../../scripts/generate_rest_list_repeated_queries_allowlist'

RSpec.describe GenerateRestListRepeatedQueriesAllowlist, feature_category: :api do
  let(:dir) { Dir.mktmpdir }
  let(:allowlist_path) { File.join(dir, 'allowlist.yml') }
  let(:output) { File.join(dir, 'rebuilt.yml') }
  let(:out) { StringIO.new }
  let(:today) { Date.new(2026, 12, 10) }
  let(:last_seen) { File.join(dir, 'last_seen.json') }

  before do
    current = { 'GET /api/:version/old' => ['users'], 'GET /api/:version/kept' => ['projects'] }
    File.write(allowlist_path, current.to_yaml)

    reports = File.join(dir, 'rspec/rest_list_repeated_queries')
    FileUtils.mkdir_p(reports)
    File.write(File.join(reports, 'job.1.ndjson'), [
      { endpoint: 'GET /api/:version/kept', table: 'projects' }.to_json,
      { endpoint: 'GET /api/:version/new', table: 'notes' }.to_json,
      { endpoint: 'GET /api/:version/new', table: nil }.to_json
    ].join("\n"))
  end

  after do
    FileUtils.rm_rf(dir)
  end

  def run(args = [dir, '--output', output, '--last-seen', last_seen])
    described_class.run(args, allowlist_path: allowlist_path, out: out, today: today)
  end

  def run_with(old_last_seen)
    File.write(last_seen, { 'GET /api/:version/old: users' => old_last_seen.iso8601 }.to_json)
    run
  end

  it 'removes an entry that no run saw for more than a week, and prints what changed' do
    run_with(today - 8)

    expect(YAML.safe_load_file(output)).to eq(
      'GET /api/:version/kept' => ['projects'],
      'GET /api/:version/new' => ['notes'],
      'GET /api/:version/projects/:id/labels' => ['find_namespaces_by_id']
    )
    expect(File.read(output)).to start_with(described_class::HEADER)
    expect(out.string).to include(
      'Can be removed: GET /api/:version/old: users',
      'Missing: GET /api/:version/new: notes',
      '1 can be removed, 2 missing.'
    )
  end

  it 'keeps an entry that a recent run saw, and dates the entries seen today' do
    run_with(today - 3)

    expect(YAML.safe_load_file(output)).to include('GET /api/:version/old' => ['users'])
    expect(out.string).to include('0 can be removed, 2 missing.')
    expect(YAML.safe_load_file(last_seen)).to eq(
      'GET /api/:version/kept: projects' => '2026-12-10',
      'GET /api/:version/new: notes' => '2026-12-10',
      'GET /api/:version/old: users' => '2026-12-07',
      'GET /api/:version/projects/:id/labels: find_namespaces_by_id' => '2026-12-10'
    )
  end

  it 'dates every entry today and removes nothing on the first run' do
    run

    expect(YAML.safe_load_file(output)).to include('GET /api/:version/old' => ['users'])
    expect(YAML.safe_load_file(last_seen).values.uniq).to eq(['2026-12-10'])
  end

  it 'stops without --last-seen' do
    expect { run([dir, '--output', output]) }.to raise_error(SystemExit)
  end

  it 'stops when there are no reports' do
    expect { run([File.join(dir, 'empty'), '--last-seen', last_seen]) }.to raise_error(SystemExit)
  end

  it 'stops with --message but without --posted' do
    args = [dir, '--last-seen', last_seen, '--message', File.join(dir, 'message.txt')]

    expect { run(args) }.to raise_error(SystemExit)
  end

  describe 'the Slack message' do
    let(:posted) { File.join(dir, 'posted.json') }
    let(:message) { File.join(dir, 'message.txt') }

    def run_posting(old_last_seen = today - 8)
      File.write(last_seen, { 'GET /api/:version/old: users' => old_last_seen.iso8601 }.to_json)
      run([dir, '--output', output, '--last-seen', last_seen, '--posted', posted, '--message', message])
    end

    it 'lists what to remove and add, and records what it posted' do
      run_posting

      expect(File.read(message)).to eq(<<~MESSAGE.chomp)
        :warning: `spec/support/rest_list_repeated_queries_allowlist.yml` is out of date.
        *Remove (no run has seen these for a week, so the N+1 looks fixed):*
        • `GET /api/:version/old`: `users` (new)
        *Add (a spec ran these queries once per row):*
        • `GET /api/:version/projects/:id/labels`: `find_namespaces_by_id` (new)
        • `GET /api/:version/new`: `notes` (new)
      MESSAGE
      expect(YAML.safe_load_file(posted)).to eq(
        'removable' => [['GET /api/:version/old', 'users']],
        'missing' => {
          'GET /api/:version/new: notes' => '2026-12-10',
          'GET /api/:version/projects/:id/labels: find_namespaces_by_id' => '2026-12-10'
        }
      )
    end

    it 'writes an empty message when every change was posted already' do
      run_posting
      run_posting

      expect(File.read(message)).to be_empty
    end

    it 'does not post a missing entry again when it comes back after a run missed it' do
      report = File.join(dir, 'rspec/rest_list_repeated_queries/job.1.ndjson')
      findings = File.read(report)
      run_posting
      File.write(report, '')
      run_posting
      File.write(report, findings)
      run_posting

      expect(File.read(message)).to be_empty
    end

    it 'leaves out a kind with no entries' do
      run_posting(today - 3)

      expect(File.read(message).scan(/^\*.+\*$/)).to eq(['*Add (a spec ran these queries once per row):*'])
    end

    it 'shows the first entries of a long list and counts the rest' do
      stub_const("#{described_class}::MESSAGE_LIMIT", 1)
      run_posting

      expect(File.read(message)).to include(
        "• `GET /api/:version/projects/:id/labels`: `find_namespaces_by_id` (new)\n• and 1 more"
      )
    end

    it 'posts an entry to remove that shows up after the missing entries were posted' do
      run_posting(today - 3)
      run_posting(today - 8)

      expect(File.read(message)).to include("• `GET /api/:version/old`: `users` (new)\n*Add")
      expect(File.read(message)).not_to include('`notes` (new)')
    end

    it 'shows the new entries first when the list is cut' do
      stub_const("#{described_class}::MESSAGE_LIMIT", 1)
      report = File.join(dir, 'rspec/rest_list_repeated_queries/job.1.ndjson')
      findings = File.read(report)
      File.write(report, '')
      run_posting(today - 3)
      File.write(report, findings)
      run_posting(today - 3)

      expect(File.read(message)).to include("• `GET /api/:version/new`: `notes` (new)\n• and 1 more")
    end

    it 'forgets a posted missing entry once the allow list has it' do
      run_posting
      File.write(allowlist_path, YAML.safe_load_file(output).to_yaml)
      run_posting

      expect(YAML.safe_load_file(posted)['missing']).to be_empty
    end

    it 'posts a missing entry again when no run saw it for more than a week' do
      run_posting
      posted_data = YAML.safe_load_file(posted)
      posted_data['missing'].transform_values! { (today - 8).iso8601 }
      File.write(posted, posted_data.to_json)
      run_posting

      expect(File.read(message)).to include('`GET /api/:version/new`: `notes`')
    end
  end
end
