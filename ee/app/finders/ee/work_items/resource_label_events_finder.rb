# frozen_string_literal: true

module EE
  module WorkItems
    module ResourceLabelEventsFinder
      extend ::Gitlab::Utils::Override

      override :execute
      def execute
        super.preload(:epic) # rubocop: disable CodeReuse/ActiveRecord -- query owned by this finder
      end

      private

      override :events
      def events
        return super unless work_item.unified_associations?

        work_item.resource_label_events
      end
    end
  end
end
