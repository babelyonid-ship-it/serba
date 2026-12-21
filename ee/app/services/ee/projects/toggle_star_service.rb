# frozen_string_literal: true

module EE
  module Projects
    module ToggleStarService
      extend ::Gitlab::Utils::Override

      override :execute
      def execute
        response = super
        return response unless response.success?

        project.maintain_elasticsearch_update if current_user.active? && project.maintaining_elasticsearch?

        response
      end
    end
  end
end
