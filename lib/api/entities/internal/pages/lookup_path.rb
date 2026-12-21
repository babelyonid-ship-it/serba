# frozen_string_literal: true

module API
  module Entities
    module Internal
      module Pages
        class LookupPath < Grape::Entity
          expose :access_control, documentation: { type: 'Boolean' }
          expose :https_only, documentation: { type: 'Boolean' }
          expose :prefix, documentation: { type: 'String' }
          expose :project_id, documentation: { type: 'Integer', format: 'int64' }
          expose :source, documentation: { type: 'Hash' }
          expose :unique_host, documentation: { type: 'String' }
          expose :root_directory, documentation: { type: 'String' }
          expose :primary_domain, documentation: { type: 'String' }
          expose :root_namespace_id, documentation: { type: 'Integer', format: 'int64' }
        end
      end
    end
  end
end
