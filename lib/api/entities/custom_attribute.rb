# frozen_string_literal: true

module API
  module Entities
    class CustomAttribute < Grape::Entity
      expose :key,
        documentation: {
          type: 'String', example: 'foo',
          desc: 'Key of the custom attribute, unique for the user, group, or project it belongs to.'
        }
      expose :value, documentation: { type: 'String', example: 'bar', desc: 'Value of the custom attribute.' }
    end
  end
end
