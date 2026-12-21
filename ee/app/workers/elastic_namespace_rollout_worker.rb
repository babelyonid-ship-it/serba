# frozen_string_literal: true

# Deprecated no-op kept so jobs already enqueued can still be processed.
# TODO: Add a `sidekiq_remove_jobs` migration next milestone, then remove this worker the milestone after.
# https://gitlab.com/gitlab-org/gitlab/-/issues/225552
class ElasticNamespaceRolloutWorker # rubocop:disable Scalability/IdempotentWorker
  include ApplicationWorker
  include Search::Worker
  prepend ::Geo::SkipSecondary

  data_consistency :always

  sidekiq_options retry: 2
  loggable_arguments 0, 2

  def perform(_plan, _percentage, _mode); end
end
