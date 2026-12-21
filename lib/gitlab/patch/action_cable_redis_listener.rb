# frozen_string_literal: true

# Keeps the Action Cable Redis listener alive across Redis restarts and failovers: Rails retries once, then ends
# the listener thread silently. Remove once Rails ships https://github.com/rails/rails/pull/57709 and
# https://github.com/rails/rails/pull/59043, tracked in https://gitlab.com/gitlab-org/gitlab/-/work_items/644813

module Gitlab
  module Patch
    module ActionCableRedisListener
      # Seconds to sleep before each reconnect attempt, about 5 minutes in total.
      RECONNECT_ATTEMPTS = ([0.1, 0.2, 0.5, 1, 2, 5] + ([10] * 30)).freeze

      # Seconds to wait for the cleanups already queued on the worker pool that a give-up restart halts.
      HALTED_POOL_TIMEOUT_S = 10

      OVERRIDDEN_LISTENER_METHODS = %i[retry_connecting? ensure_listener_running].freeze
      CALLED_LISTENER_METHODS = %i[when_connected resubscribe].freeze

      def self.prepended(listener)
        missing = OVERRIDDEN_LISTENER_METHODS.reject { |method| listener.instance_method(method).super_method } +
          CALLED_LISTENER_METHODS.reject { |method| listener.private_method_defined?(method) }
        return if missing.empty?

        raise "#{listener} no longer defines #{missing.map { |method| "##{method}" }.join(', ')}, so #{name} " \
          'no longer applies. Check whether Rails now restarts the listener itself and remove this patch if it does.'
      end

      # rubocop:disable Gitlab/ModuleWithInstanceVariables -- patches a Rails class, whose state is in instance variables

      def initialize(adapter, config_options, *rest)
        super(adapter, { reconnect_attempts: RECONNECT_ATTEMPTS }.merge(config_options), *rest)

        @gave_up = false
        @shutting_down = false
      end

      # @note Rails waits for the listener thread to end, so a shutdown also ends the retry loop.
      def shutdown
        @subscription_lock.synchronize { @shutting_down = true }
        super
        nil
      end

      private

      # @note Rails calls this inside @subscription_lock, which also guards @gave_up.
      def ensure_listener_running
        super unless @gave_up
        nil
      end

      # @note Returns false once the listener is shut down or the schedule is exhausted.
      def retry_connecting?
        return false if @shutting_down
        # A shutdown can arrive during the sleep in super
        return !@shutting_down if super

        restart_action_cable_server($!)
        false
      end

      # @note Restarting disconnects the clients, so they reconnect and subscribe again on a fresh listener.
      def restart_action_cable_server(cause)
        Gitlab::AppJsonLogger.error(
          class: self.class.name,
          message: 'ActionCable Redis listener gave up reconnecting, restarting the Action Cable server',
          Labkit::Fields::ERROR_TYPE => cause.class.name,
          Labkit::Fields::ERROR_MESSAGE => cause.message
        )

        # shutdown waits for this thread to end, which it never would from inside this thread. @gave_up stops
        # subscribes that arrive during the restart from starting a thread with the spent schedule.
        # Checking @shutting_down under the lock means a shutdown that passed its @thread.nil? check keeps @thread.
        restarting = @subscription_lock.synchronize do
          next false if @shutting_down

          @gave_up = true
          @thread = nil
          true
        end
        restart_server_and_close_connections if restarting
        nil
      rescue StandardError => e
        # If the log or the restart failed before the restart shut this adapter down, the server still uses it, so
        # let the next subscribe start a listener with a fresh schedule that also subscribes the existing channels.
        @subscription_lock.synchronize do
          unless @shutting_down
            @gave_up = false
            @thread = nil
            @reconnect_attempt = 0
            when_connected { resubscribe }
          end
        end
        Gitlab::ErrorTracking.track_exception(e)
        nil
      end
      # rubocop:enable Gitlab/ModuleWithInstanceVariables

      # @note The restart halts the worker pool that the closed connections post their cleanup to, so they would
      #   stay in `server.connections` with their channels subscribed. The halted pool still runs cleanups queued
      #   before the halt, so wait for those, then run the rest on the new pool.
      def restart_server_and_close_connections
        server = ::ActionCable.server
        connections = server.connections.dup
        halted_pool = server.worker_pool if connections.any?
        server.restart
        return unless halted_pool

        halted_pool.executor.wait_for_termination(HALTED_POOL_TIMEOUT_S)

        (connections & server.connections).each do |connection|
          server.worker_pool.async_invoke(connection, :handle_close)
        end

        nil
      end
    end
  end
end
