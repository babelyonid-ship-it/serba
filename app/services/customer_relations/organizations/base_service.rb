# frozen_string_literal: true

module CustomerRelations
  module Organizations
    class BaseService < ::BaseGroupService
      private

      def error(message)
        ServiceResponse.error(message: Array(message))
      end
    end
  end
end
