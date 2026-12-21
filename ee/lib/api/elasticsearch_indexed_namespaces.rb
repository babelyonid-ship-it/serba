# frozen_string_literal: true

# NOTE: These endpoints are deprecated and for GitLab.com use only.
# They were originally used to control rollout for advanced search but are no longer in use,
# and now do nothing.
module API
  class ElasticsearchIndexedNamespaces < ::API::Base
    before { authenticated_as_admin! }

    feature_category :global_search
    urgency :low

    resource :elasticsearch_indexed_namespaces do
      desc 'Rollout namespaces to be indexed up to n%' do
        detail <<~TEXT
          This feature was introduced in GitLab 12.7.

          **DEPRECATED**: This endpoint is deprecated and for GitLab.com use only.

          This endpoint no longer does anything. It validates its parameters and returns `200 OK`, but does not change which namespaces are indexed.
        TEXT
        success code: 200
        tags %w[advanced_search_rollout]
        failure [
          { code: 400, message: 'Bad request' },
          { code: 401, message: 'Unauthorized' },
          { code: 403, message: 'Forbidden' }
        ]
      end
      params do
        requires :percentage, type: Integer, values: 0..100,
          desc: 'Percentage of namespaces to enable or disable Elasticsearch indexing for.'
        requires :plan, type: String, values: ::GitlabSubscriptions::SystemDefined::Plan::PAID_HOSTED_PLANS,
          desc: 'Subscription tier to rollout Elasticsearch for.'
      end
      route_setting :authorization,
        permissions: :update_elasticsearch_indexed_namespace, boundary_type: :instance,
        assignable_when: [:admin]
      put 'rollout' do
        status :ok
        {}
      end

      desc 'Rollback namespaces to be indexed down to n%' do
        detail <<~TEXT
          This feature was introduced in GitLab 12.7.

          **DEPRECATED**: This endpoint is deprecated and for GitLab.com use only.

          This endpoint no longer does anything. It validates its parameters and returns `200 OK`, but does not change which namespaces are indexed.
        TEXT
        success code: 200
        tags %w[advanced_search_rollout]
        failure [
          { code: 400, message: 'Bad request' },
          { code: 401, message: 'Unauthorized' },
          { code: 403, message: 'Forbidden' }
        ]
      end
      params do
        requires :percentage, type: Integer, values: 0..100,
          desc: 'Percentage of namespaces to enable or disable Elasticsearch indexing for.'
        requires :plan, type: String, values: ::GitlabSubscriptions::SystemDefined::Plan::PAID_HOSTED_PLANS,
          desc: 'Subscription tier to rollout Elasticsearch for.'
      end
      route_setting :authorization,
        permissions: :update_elasticsearch_indexed_namespace, boundary_type: :instance,
        assignable_when: [:admin]
      put 'rollback' do
        status :ok
        {}
      end
    end
  end
end
