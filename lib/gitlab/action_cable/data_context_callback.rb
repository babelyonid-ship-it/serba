# frozen_string_literal: true

module Gitlab
  module ActionCable
    # @note `Current` is reset after each unit of work, so the data context of the
    #   connection is set again for every channel action, timer, and broadcast.
    module DataContextCallback
      def self.install
        ::ActionCable::Server::Worker.set_callback :work, :around, &wrapper
      end

      def self.wrapper
        ->(_, inner) do
          # The setter pushes an application context. Worker threads are reused, so pop it after the work.
          ::Gitlab::ApplicationContext.with_raw_context do
            ::Current.data_context = connection.data_context

            inner.call
          end
        end
      end
    end
  end
end
