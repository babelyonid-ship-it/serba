# frozen_string_literal: true

require 'rubocop'
require 'delegate'
require 'openssl'

module RuboCop
  # Upstream puts the whole merged config into every file's cache key, so editing one
  # .rubocop_todo file invalidates every entry. Here the key only gets the exclusions
  # that name the file being checked.
  module ResultCachePatch
    class FileConfig < SimpleDelegator
      def initialize(config, file)
        super(config)
        @file = file
      end

      def signature
        ResultCachePatch.signature(__getobj__, @file)
      end
    end

    FileConfigStore = Struct.new(:store) do
      def for_file(file)
        FileConfig.new(store.for_file(file), file)
      end
    end

    module Checksum
      private

      def file_checksum(file, config_store)
        super(file, FileConfigStore.new(config_store))
      end
    end

    class << self
      def signature(config, file)
        base, excluders = (@splits ||= ObjectSpace::WeakKeyMap.new)[config] ||= split(config)

        "#{base}#{excluders[File.expand_path(file)]}"
      end

      private

      def split(config)
        base = config.to_h.dup
        excluders = Hash.new('')

        base.each do |cop, options|
          next unless options.is_a?(Hash) && options.key?('Exclude')

          literals, globs = Array(options['Exclude']).partition { |entry| literal?(entry) }
          literals.each { |path| excluders[path] += "#{cop}," }
          rest = options.except('Exclude')
          base[cop] = globs.empty? ? rest : rest.merge('Exclude' => globs)
        end

        [OpenSSL::Digest::SHA256.hexdigest(base.to_s), excluders]
      end

      # @note Relative entries stay in the base, because lookups use absolute paths.
      def literal?(entry)
        entry.is_a?(String) && entry.start_with?('/') && !PathUtil.glob?(entry)
      end
    end
  end

  ResultCache.prepend(ResultCachePatch::Checksum)
end
