# frozen_string_literal: true

module Gitlab
  module SidekiqVersioning
    class Middleware
      def call(worker, job, _queue)
        worker.job_version = job['version'] if worker.is_a?(ApplicationWorker)

        yield
      end
    end
  end
end
