# frozen_string_literal: true

module API
  module Entities
    module Helm
      class Index < Grape::Entity
        expose :api_version, as: :apiVersion, documentation: { type: 'String' }
        expose :entries, documentation: { type: 'Hash' }
        expose :generated, documentation: { type: 'String' }
        expose :server_info, as: :serverInfo, documentation: { type: 'Hash' }
      end
    end
  end
end
