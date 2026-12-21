# frozen_string_literal: true

module Security
  module DependencyFirewall
    module CacheCheck
      # Assembles the shell that checks packages restored from the CI cache. The parts live beside this file:
      # one file per package manager in readers/, the package listing in list.sh and the check itself in
      # check.sh. A caller that only needs the listing, such as a runner hook, uses .library.
      module Script
        DIRECTORY = __dir__.freeze

        # To support another package manager, add readers/<name>.sh and list it here.
        READERS = %w[npm pnpm yarn maven gradle pip bundler go cargo].freeze

        def self.library
          [*READERS.map { |name| read("readers/#{name}.sh") }, read('list.sh')].join("\n")
        end

        def self.script
          [library, read('check.sh')].join("\n")
        end

        def self.read(path)
          File.read(File.join(DIRECTORY, path))
        end
        private_class_method :read
      end
    end
  end
end
