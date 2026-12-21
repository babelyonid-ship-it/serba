# frozen_string_literal: true

module Security
  module DependencyFirewall
    module JobInjection
      # Abstract: wraps each script job with one Dependency Firewall feature's scripts. Shared by every
      # feature that injects into jobs; each subclasses it, so turning one off never removes another's step.
      # Runs before jobs inherit `default` (after includes/extends/!reference resolve), so it resolves that itself.
      class Processor
        # The runner (hence OS) isn't known at config time, so detect Windows by the job's tags/image;
        # its PowerShell can't parse POSIX shell, so those jobs are left unwrapped.
        WINDOWS_TAG = /windows/i
        WINDOWS_IMAGE = %r{windows|servercore|nanoserver|ltsc\d{4}|dotnet/framework}i

        # Deprecated top-level keywords that act as `default`.
        GLOBAL_DEFAULT_KEYS = %i[before_script after_script image cache].freeze

        def initialize(config, before_script: [], after_script: [])
          raise Gitlab::AbstractMethodError if instance_of?(Processor)

          @config = config
          @before_script = before_script
          @after_script = after_script
        end

        # @note Each pass prepends, so the pass that runs last puts its before_script first.
        def perform
          config.each do |name, job|
            next unless wrappable?(name, job)

            scripts = before_script_for(job)
            job[:before_script] = [*scripts, *Array(inherited(job, :before_script))] if scripts.any?
            job[:after_script] = [*Array(inherited(job, :after_script)), *after_script] if after_script.any?
          end

          config
        end

        private

        attr_reader :config, :before_script, :after_script

        def wrappable?(name, job)
          # Script jobs only: reserved root keys (e.g. `variables`) can carry a `script` key but are
          # not jobs; `run` (CI steps) jobs reject before_script; Windows jobs run PowerShell.
          return false if ::Gitlab::Ci::Config::Entry::Root.reserved_nodes_names.include?(name)

          ::Gitlab::Ci::Config::Entry::Job.matching?(name, job) && !job.key?(:run) && !windows?(job)
        end

        # @note A subclass overrides this to add lines that depend on the job. The default is the same for every job.
        def before_script_for(_job)
          before_script
        end

        def windows?(job)
          image = inherited(job, :image)
          image = image[:name] if image.is_a?(Hash)

          Array(inherited(job, :tags)).any? { |tag| tag.to_s.match?(WINDOWS_TAG) } ||
            image.to_s.match?(WINDOWS_IMAGE)
        end

        def inherited(job, key)
          # Job's own value, else the inherited default (or the deprecated top-level keyword); an
          # explicit null counts as unset, as in GitLab's own inheritance.
          return job[key] unless job[key].nil?
          return unless inherits_default?(job, key)
          return default[key] unless default[key].nil?

          config[key] if GLOBAL_DEFAULT_KEYS.include?(key)
        end

        def default
          @default ||= config[:default].is_a?(Hash) ? config[:default] : {}
        end

        def inherits_default?(job, key)
          inherit = job[:inherit][:default] if job[:inherit].is_a?(Hash)
          return true if inherit.nil? || inherit == true
          return inherit.map(&:to_s).include?(key.to_s) if inherit.is_a?(Array)

          false
        end
      end
    end
  end
end
