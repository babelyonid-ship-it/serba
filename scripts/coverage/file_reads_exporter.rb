#!/usr/bin/env ruby
# frozen_string_literal: true

require 'net/http'
require 'uri'

# Inserts the file-read capture TSVs (file, scope, kind, reader; no header) written by
# Tooling::FileReads::ForkRunner into <database>.file_reads_per_spec over the ClickHouse
# HTTP interface. Each file is deleted once it has been read, so the export job's disk
# use stays bounded across batches. Exits 0 when no file matches (capture was off) and 1 when
# files matched but no row was inserted. Retries are safe: file_reads_per_spec is a ReplacingMergeTree
# keyed on (project, file, scope, kind, reader), so a repeated insert collapses on merge.
#
# Env: CLICKHOUSE_URL, CLICKHOUSE_DATABASE, CLICKHOUSE_USERNAME,
#      GLCI_CLICKHOUSE_METRICS_PASSWORD, CI_PIPELINE_ID, CI_PROJECT_PATH,
#      optional CAPTURED_SHA (defaults to CI_COMMIT_SHA).
class FileReadsExporter
  DEFAULT_GLOB = 'file_reads/*.tsv'
  FLUSH_BYTES = 64 * 1024 * 1024
  COLUMNS = 4

  def initialize(glob: DEFAULT_GLOB, env: ENV)
    @glob = glob
    @env = env
  end

  def run
    files = Dir.glob(@glob)
    if files.empty?
      puts "file_reads_exporter: no files match #{@glob}, nothing to export."
      return 0
    end

    seen_boot = {}
    buffer = +''
    sent = 0

    files.each do |path|
      File.foreach(path) do |line|
        cols = line.chomp.split("\t", -1)
        next unless cols.size == COLUMNS
        # Boot rows repeat in every shard, so keep one copy per call (one batch of shards in CI).
        next if cols[1] == 'boot' && seen_boot.key?(line)

        seen_boot[line] = true if cols[1] == 'boot'
        buffer << line
        sent += 1
        next if buffer.bytesize < FLUSH_BYTES

        insert(buffer)
        buffer = +''
      end
      File.delete(path)
    end

    insert(buffer) unless buffer.empty?

    if sent == 0
      warn "file_reads_exporter: #{files.size} files matched #{@glob} but none had a valid row, nothing was inserted."
      return 1
    end

    puts "file_reads_exporter: inserted #{sent} rows from #{files.size} files"
    0
  rescue StandardError => e
    warn "file_reads_exporter: #{e.class}: #{e.message[0, 300]}"
    1
  end

  private

  def insert(body)
    uri = insert_uri
    request = Net::HTTP::Post.new(uri)
    request.basic_auth(@env.fetch('CLICKHOUSE_USERNAME'), @env.fetch('GLCI_CLICKHOUSE_METRICS_PASSWORD'))
    request.body = body

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', read_timeout: 300) do |http|
      http.request(request)
    end
    return if response.is_a?(Net::HTTPSuccess)

    raise "ClickHouse insert failed with HTTP #{response.code}: #{response.body.to_s[0, 300]}"
  end

  def insert_uri
    uri = URI(@env.fetch('CLICKHOUSE_URL'))
    uri.query = URI.encode_www_form(
      'query' => query,
      'param_project' => @env.fetch('CI_PROJECT_PATH'),
      'param_pipeline' => @env.fetch('CI_PIPELINE_ID'),
      'param_sha' => @env['CAPTURED_SHA'] || @env.fetch('CI_COMMIT_SHA', ''),
      'async_insert' => 0,
      'input_format_tsv_empty_as_default' => 1
    )
    uri
  end

  def query
    <<~SQL.tr("\n", ' ')
      INSERT INTO #{@env.fetch('CLICKHOUSE_DATABASE')}.file_reads_per_spec
      (timestamp, ci_project_path, ci_pipeline_id, captured_sha, file, scope, kind, reader)
      SELECT now64(3), {project:String}, {pipeline:UInt64}, {sha:String}, file, scope, kind, reader
      FROM input('file String, scope String, kind String, reader String')
      FORMAT TabSeparated
    SQL
  end
end

exit(FileReadsExporter.new(glob: ARGV.fetch(0, FileReadsExporter::DEFAULT_GLOB)).run) if $PROGRAM_NAME == __FILE__
