# frozen_string_literal: true

# Extend the Feature class with the ability to stub feature flags.
module StubbedFeature
  extend ActiveSupport::Concern

  class MemoryAdapter < Flipper::Adapters::Memory
    def feature?(key)
      synchronize { @source.key?(key) }
    end
  end

  class_methods do
    # Turn stubbed feature flags on or off.
    def stub=(stub)
      @stub = stub
    end

    def stub?
      @stub.nil? || @stub
    end

    # Wipe any previously set feature flags.
    def reset_flipper
      @flipper = nil
    end

    # Replace #flipper method with the optional stubbed/unstubbed version.
    def flipper
      if stub?
        @flipper ||= Flipper.new(MemoryAdapter.new)
      else
        super
      end
    end

    # Replace #enabled? method with the optional stubbed/unstubbed version.
    def enabled?(*args, **kwargs)
      feature_flag = super
      return feature_flag unless stub?

      # A feature flag that is not persisted is enabled, unless it is listed in
      # `StubFeatureFlags::FLAGS_OFF_BY_DEFAULT`. `super` runs first to validate
      # the arguments and the flag definition.
      return feature_flag if Feature.persisted_name?(args.first)

      # Decided here and not by disabling the flag after each example: that
      # would touch Flipper while the example's mocks are still active.
      StubFeatureFlags::FLAGS_OFF_BY_DEFAULT.exclude?(args.first.to_sym)
    end

    # Flipper::Adapters::Memory#features builds a Set of every stubbed name per call
    def persisted_name?(feature_name)
      return super unless stub?

      adapter = flipper.adapter
      adapter = adapter.adapter if adapter.is_a?(Flipper::Adapters::Memoizable)
      return super unless adapter.is_a?(MemoryAdapter)

      adapter.feature?(feature_name.to_s)
    end

    # Turn feature flag state logging on or off, off by default.
    def log_feature_flag_states=(log_feature_flag_states)
      @log_feature_flag_states = log_feature_flag_states
    end

    # Specs opt in with the :log_feature_flag_states metadata.
    def log_feature_flag_states?(key)
      return false unless @log_feature_flag_states

      super
    end

    private

    def database_exists?
      # We use an in-memory store when stubbed so we can skip the DB existence checks
      return true if stub?

      super
    end
  end
end
