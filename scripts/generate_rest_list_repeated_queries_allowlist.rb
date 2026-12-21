#!/usr/bin/env ruby
# frozen_string_literal: true

# Rebuilds spec/support/rest_list_repeated_queries_allowlist.yml from the reports in CI job artifacts.
# See https://docs.gitlab.com/development/api_styleguide/#verifying-with-tests

require 'date'
require 'json'
require 'optparse'
require 'yaml'

module GenerateRestListRepeatedQueriesAllowlist
  ALLOWLIST_PATH = File.expand_path('../spec/support/rest_list_repeated_queries_allowlist.yml', __dir__)
  HEADER = <<~YAML
    # Endpoints and tables allowed to run a query once per row
    # in REST list request specs. See rest_list_repeated_queries.rb.
    # Remove an entry once its N+1 is fixed.
  YAML
  # Seen only in the as-if-FOSS pipeline, which never runs on master, so the reports there can't show them.
  FOSS_ONLY = { 'GET /api/:version/projects/:id/labels' => ['find_namespaces_by_id'] }.freeze
  # Some per-row queries depend on what earlier requests cached, so one run misses them.
  # An entry counts as fixed only when no run has seen it for this many days.
  MAX_UNSEEN_DAYS = 7
  # Entries listed per kind in the Slack message; the job log has the rest.
  MESSAGE_LIMIT = 10

  def self.run(argv, allowlist_path: ALLOWLIST_PATH, out: $stdout, today: Time.now.utc.to_date)
    output = allowlist_path
    last_seen_path = nil
    posted_path = nil
    message_path = nil
    dirs = OptionParser.new do |opts|
      opts.banner = "Usage: #{$PROGRAM_NAME} <folder with downloaded rspec/ artifacts> --last-seen PATH [options]"
      opts.on('--output PATH', 'Where to write the list (default: the allow list itself)') { |path| output = path }
      opts.on('--last-seen PATH', 'JSON file with the day each entry was last seen, updated in place') do |path|
        last_seen_path = path
      end
      opts.on('--posted PATH', 'JSON file with the changes already posted to Slack, updated in place') do |path|
        posted_path = path
      end
      opts.on('--message PATH', 'Where to write the Slack message, empty unless a change was not posted yet') do |path|
        message_path = path
      end
    end.parse(argv)
    abort 'Pass --last-seen.' unless last_seen_path
    abort 'Pass --posted with --message.' if message_path && !posted_path

    files = dirs.flat_map { |dir| Dir.glob(File.join(dir, '**/rest_list_repeated_queries/*.ndjson')) }
    abort 'No reports found.' if files.empty?

    seen = pairs(build(files))
    current = pairs(YAML.safe_load_file(allowlist_path) || {})
    removable = update_last_seen(last_seen_path, current, seen, today)
    kept = (current - removable) | seen

    missing = seen - current
    removable.each { |pair| out.puts "Can be removed: #{pair.join(': ')}" }
    missing.each { |pair| out.puts "Missing: #{pair.join(': ')}" }

    File.write(output, HEADER + to_list(kept).to_yaml)
    out.puts "#{removable.size} can be removed, #{missing.size} missing. Wrote #{output}"
    write_message(message_path, posted_path, current, removable, missing, today) if message_path
  end

  # @note The message stays empty unless a change was not posted yet. A posted missing entry stays
  #   posted while the allow list lacks it and a run saw it in the last MAX_UNSEEN_DAYS, because a run
  #   can miss it. An entry that can be removed is stable, since only a week unseen makes it removable.
  def self.write_message(path, posted_path, current, removable, missing, today)
    posted = File.exist?(posted_path) ? JSON.parse(File.read(posted_path)) : {}
    current_keys = current.map { |pair| pair.join(': ') }
    posted_missing = posted.fetch('missing', {}).reject do |key, date|
      current_keys.include?(key) || today - Date.iso8601(date) > MAX_UNSEEN_DAYS
    end
    new_missing = missing.reject { |pair| posted_missing.key?(pair.join(': ')) }
    missing.each { |pair| posted_missing[pair.join(': ')] = today.iso8601 }
    new_changes = (removable - posted.fetch('removable', [])) | new_missing
    File.write(posted_path, JSON.pretty_generate('removable' => removable.sort, 'missing' => posted_missing.sort.to_h))
    File.write(path, new_changes.empty? ? '' : message(removable, missing, new_changes))
  end

  def self.message(removable, missing, new_changes)
    lines = [':warning: `spec/support/rest_list_repeated_queries_allowlist.yml` is out of date.']
    lines += message_section(
      'Remove (no run has seen these for a week, so the N+1 looks fixed):', removable, new_changes
    )
    lines += message_section('Add (a spec ran these queries once per row):', missing, new_changes)
    lines.join("\n")
  end

  def self.message_section(title, entries, new_changes)
    return [] if entries.empty?

    fresh, seen_before = entries.partition { |pair| new_changes.include?(pair) }
    shown = (fresh + seen_before).first(MESSAGE_LIMIT).map do |pair|
      "• `#{pair[0]}`: `#{pair[1]}`#{' (new)' if new_changes.include?(pair)}"
    end
    shown << "• and #{entries.size - MESSAGE_LIMIT} more" if entries.size > MESSAGE_LIMIT
    ["*#{title}*", *shown]
  end

  # @note An entry with no date yet starts today, so the first run never reports anything as removable.
  # @return [Array] the entries no run has seen for more than MAX_UNSEEN_DAYS
  def self.update_last_seen(path, current, seen, today)
    dates = File.exist?(path) ? JSON.parse(File.read(path)) : {}
    dates = (current | seen).to_h do |pair|
      key = pair.join(': ')
      [key, seen.include?(pair) || !dates.key?(key) ? today.iso8601 : dates[key]]
    end
    File.write(path, JSON.pretty_generate(dates.sort.to_h))
    current.select { |pair| today - Date.iso8601(dates[pair.join(': ')]) > MAX_UNSEEN_DAYS }
  end

  def self.build(files)
    allowlist = Hash.new { |hash, endpoint| hash[endpoint] = [] }
    FOSS_ONLY.each { |endpoint, tables| allowlist[endpoint] |= tables }
    files.each do |file|
      File.foreach(file) do |line|
        finding = JSON.parse(line)
        allowlist[finding['endpoint']] |= [finding['table']] if finding['table']
      end
    end
    allowlist
  end

  def self.pairs(list)
    list.flat_map { |endpoint, tables| tables.map { |table| [endpoint, table] } }
  end

  def self.to_list(pairs)
    pairs.group_by(&:first).sort.to_h { |endpoint, entries| [endpoint, entries.map(&:last).sort] }
  end
end

GenerateRestListRepeatedQueriesAllowlist.run(ARGV) if $PROGRAM_NAME == __FILE__
