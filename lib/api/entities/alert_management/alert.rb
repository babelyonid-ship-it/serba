# frozen_string_literal: true

module API
  module Entities
    module AlertManagement
      class Alert < Grape::Entity
        expose :iid, documentation: { type: 'Integer' }
        expose :title, documentation: { type: 'String' }
      end
    end
  end
end
