# frozen_string_literal: true

module EE
  module Projects
    module CleanupService
      extend ::Gitlab::Utils::Override

      override :execute
      def execute
        super.tap do |completed|
          project.repository.log_geo_updated_event if completed
        end
      end
    end
  end
end
