# frozen_string_literal: true

module API
  module Entities
    module Provider
      class Gcp < Grape::Entity
        expose :cluster_id, documentation: { type: 'Integer', format: 'int64' }
        expose :status_name, documentation: { type: 'String' }
        expose :gcp_project_id, documentation: { type: 'String' }
        expose :zone, documentation: { type: 'String' }
        expose :machine_type, documentation: { type: 'String' }
        expose :num_nodes, documentation: { type: 'Integer' }
        expose :endpoint, documentation: { type: 'String' }
      end
    end
  end
end
