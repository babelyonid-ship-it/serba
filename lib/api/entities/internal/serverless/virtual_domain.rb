# frozen_string_literal: true

module API
  module Entities
    module Internal
      module Serverless
        class VirtualDomain < Grape::Entity
          expose :certificate, documentation: { type: 'String' }
          expose :key, documentation: { type: 'String' }
          expose :lookup_paths, using: ::API::Entities::Internal::Serverless::LookupPath, documentation: { is_array: true }
        end
      end
    end
  end
end
