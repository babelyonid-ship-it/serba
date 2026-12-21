# frozen_string_literal: true

module API
  module Entities
    module InternalPostReceive
      class Message < Grape::Entity
        expose :message, documentation: { type: 'String' }
        expose :type, documentation: { type: 'String' }
      end
    end
  end
end
