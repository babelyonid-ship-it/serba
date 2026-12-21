# frozen_string_literal: true

module EE
  module Gitlab
    module Workhorse
      extend ActiveSupport::Concern

      class_methods do
        extend ::Gitlab::Utils::Override

        # @see ::Gitlab::GitEgressLimit.call_metadata for the egress limit added to an upload-pack's call metadata
        override :git_http_ok
        def git_http_ok(repository, repo_type, user, action, geo_replication: false, **kwargs)
          super(repository, repo_type, user, action, **kwargs).tap do |attrs|
            next unless action.to_s == 'git_upload_pack' && repo_type.project?
            # A Geo secondary's replication fetch is no user's egress, and refusing it would stop Geo replicating.
            next if geo_replication

            attrs[:GitalyServer][:call_metadata].merge!(::Gitlab::GitEgressLimit.call_metadata(repository.container))
          end
        end
      end
    end
  end
end
