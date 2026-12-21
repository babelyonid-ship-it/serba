# frozen_string_literal: true

require_relative 'recorder'

module Tooling
  module FileReads
    # Prepends read hooks on IO, File and Dir that feed a Recorder. YAML.load_file and safe_load_file go through
    # File.open, so they are covered too.
    #
    # Not hooked, so reads through them are missed: Dir.children, Dir.entries, Dir.each_child, File.exist? and the
    # other File predicates, File.stat, IO.copy_stream, and reads from C extensions that open files themselves.
    module Hooks
      class << self
        attr_reader :recorder

        def install!(root:)
          return recorder if recorder

          @recorder = Recorder.new(root: root)
          IO.singleton_class.prepend(IOHooks)
          File.singleton_class.prepend(FileHooks)
          Dir.singleton_class.prepend(DirHooks)
          install_bootsnap_hook
          recorder
        end

        # @note Bootsnap's YAML compile cache reads the file in C, so `YAML.load_file` never reaches File.open.
        def install_bootsnap_hook
          require 'bootsnap'
          return unless defined?(::Bootsnap::CompileCache::Native)

          ::Bootsnap::CompileCache::Native.singleton_class.prepend(BootsnapHooks)
        rescue LoadError
          nil # Bootsnap is not part of the bundle: nothing bypasses the File hooks
        end

        # @note Opening a file for writing is not a read: the JSON report and NDJSON writers would show up otherwise.
        def read_mode?(args, kwargs)
          mode = kwargs[:mode] || args.first
          case mode
          when String then mode.start_with?('r')
          when Integer then (mode & File::WRONLY) == 0
          else true
          end
        end
      end

      module IOHooks
        %i[read readlines foreach binread].each do |name|
          define_method(name) do |path, *args, **kwargs, &block|
            Hooks.recorder.record('read', path)
            super(path, *args, **kwargs, &block)
          end
        end
      end

      module FileHooks
        def open(path, *args, **kwargs, &block)
          Hooks.recorder.record('read', path) if Hooks.read_mode?(args, kwargs)
          super
        end

        def new(path, *args, **kwargs, &block)
          Hooks.recorder.record('read', path) if Hooks.read_mode?(args, kwargs)
          super
        end
      end

      # Bootsnap calls `Native.fetch(cache_dir, [nil,] path, handler, args)` for compiled YAML (and Ruby, filtered
      # later). The argument list differs between Bootsnap versions, so the path is the first String after cache_dir.
      module BootsnapHooks
        def fetch(cache_dir, *rest)
          path = rest.find { |arg| arg.is_a?(String) }
          Hooks.recorder.record('read', path) if path
          super
        end
      end

      module DirHooks
        def glob(pattern, *args, base: nil, **kwargs, &block)
          Array(pattern).each { |single| Hooks.recorder.record('glob', single, base: base) }
          super(pattern, *args, **(base ? kwargs.merge(base: base) : kwargs), &block)
        end

        def [](*patterns, base: nil, **kwargs)
          patterns.flatten.each { |single| Hooks.recorder.record('glob', single, base: base) }
          super(*patterns, **(base ? kwargs.merge(base: base) : kwargs))
        end
      end
    end
  end
end
