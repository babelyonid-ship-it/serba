# frozen_string_literal: true

module API
  module Entities
    module Terraform
      class ModuleVersion < Grape::Entity
        expose :name, documentation: { type: 'String' }
        expose :provider, documentation: { type: 'String' }
        expose :providers, documentation: { type: 'String', is_array: true }
        expose :root, documentation: { type: 'Hash' }
        expose :source, documentation: { type: 'String' }
        expose :submodules, documentation: { type: 'String', is_array: true }
        expose :version, documentation: { type: 'String' }
        expose :versions, documentation: { type: 'String', is_array: true }
      end
    end
  end
end
