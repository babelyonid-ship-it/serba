# frozen_string_literal: true

module API
  module Entities
    module Internal
      module Pages
        class VirtualDomain < Grape::Entity
          expose :certificate, documentation: { type: 'String' }
          expose :key, documentation: { type: 'String' }
          expose :root_namespace_id, documentation: { type: 'Integer', format: 'int64' }
          expose :lookup_paths, using: ::API::Entities::Internal::Pages::LookupPath, documentation: { is_array: true }
        end
      end
    end
  end
end
