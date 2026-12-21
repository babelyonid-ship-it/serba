# frozen_string_literal: true

module API
  module Entities
    class Cluster < Grape::Entity
      expose :id, documentation: { type: 'Integer', format: 'int64' }
      expose :name, documentation: { type: 'String' }
      expose :created_at, documentation: { type: 'DateTime' }
      expose :domain, documentation: { type: 'String' }
      expose :enabled, documentation: { type: 'Boolean' }
      expose :managed, documentation: { type: 'Boolean' }
      expose :provider_type, documentation: { type: 'String' }
      expose :platform_type, documentation: { type: 'String' }
      expose :environment_scope, documentation: { type: 'String' }
      expose :cluster_type, documentation: { type: 'String' }
      expose :namespace_per_environment, documentation: { type: 'Boolean' }
      expose :user, using: ::API::Entities::UserBasic
      expose :platform_kubernetes, using: ::API::Entities::Platform::Kubernetes
      expose :provider_gcp, using: ::API::Entities::Provider::Gcp
      expose :management_project, using: ::API::Entities::ProjectIdentity
    end
  end
end
