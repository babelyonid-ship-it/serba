# frozen_string_literal: true

module Gitlab
  class Proxy
    class << self
      def detect_proxy
        env.select { |k, _v| /_proxy$/i =~ k }
      end

      private

      def env
        ENV
      end
    end
  end
end
