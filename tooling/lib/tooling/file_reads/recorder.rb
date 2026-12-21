# frozen_string_literal: true

module Tooling
  module FileReads
    # Collects which non-Ruby repo files are read or globbed, per scope (a spec file, or `boot`).
    class Recorder
      BOOT_SCOPE = 'boot'
      # `knapsack/` is the CI duration report that the RSpecRunTime formatter reads when each child starts.
      SKIP_PREFIXES = %w[
        tmp/ log/ node_modules/ vendor/ .git/ .bundle/ coverage/ file_reads/ rspec/ public/assets/ public/packs/
        knapsack/
      ].freeze
      # Frames under these prefixes are never the reader: the hooks themselves and gems vendored in the repo.
      READER_SKIP_PREFIXES = %w[tooling/lib/tooling/file_reads/ vendor/ .bundle/ node_modules/].freeze
      SUPPORT_PREFIX = 'spec/support/'
      CALLER_DEPTH = 60

      def self.parse_tsv(tsv)
        tsv.each_line.to_h { |line| [line.chomp.split("\t", 4), true] }
      end

      attr_accessor :scope
      attr_reader :rows

      def initialize(root:)
        @root = "#{File.realpath(root).chomp('/')}/"
        @scope = BOOT_SCOPE
        @rows = {}
        @mutex = Mutex.new
      end

      def record(kind, path, base: nil)
        return if Thread.current.thread_variable_get(:tooling_file_reads_active)

        Thread.current.thread_variable_set(:tooling_file_reads_active, true)
        begin
          rel = relative(path, base)
          if keep?(rel)
            row = [rel, @scope, kind, reader_file]
            @mutex.synchronize { @rows[row] = true }
          end
        rescue StandardError
          nil # a hook must never fail the code under test: drop the row
        ensure
          Thread.current.thread_variable_set(:tooling_file_reads_active, false)
        end
      end

      # @note Also called in a forked child: the parent may have held the mutex at fork time (another thread
      #   recording), and the child would wait on it forever, so the child starts with a fresh one.
      def reset!
        @mutex = Mutex.new
        @rows = {}
      end

      def merge!(other_rows)
        @mutex.synchronize { @rows.merge!(other_rows) }
      end

      def to_tsv
        @mutex.synchronize { @rows.each_key.map { |columns| "#{columns.join("\t")}\n" }.join }
      end

      private

      def relative(path, base)
        path = path.to_path if path.respond_to?(:to_path)
        return unless path.is_a?(String)

        base = base.to_path if base.respond_to?(:to_path)
        path = File.join(base, path) if base.is_a?(String) && !path.start_with?('/')
        absolute = File.expand_path(path)
        absolute.delete_prefix(@root) if absolute.start_with?(@root)
      end

      def reader_file
        support = nil # spec/support frames only count when no other repo frame exists

        caller_locations(1, CALLER_DEPTH)&.each do |location|
          rel = repo_relative(location.absolute_path)
          next if rel.nil? || READER_SKIP_PREFIXES.any? { |prefix| rel.start_with?(prefix) }
          return rel unless rel.start_with?(SUPPORT_PREFIX)

          support ||= rel
        end

        support.to_s
      end

      def repo_relative(absolute)
        absolute.delete_prefix(@root) if absolute&.start_with?(@root)
      end

      def keep?(rel)
        return false if rel.nil? || rel.empty? || rel.end_with?('.rb')

        SKIP_PREFIXES.none? { |prefix| rel.start_with?(prefix) }
      end
    end
  end
end
