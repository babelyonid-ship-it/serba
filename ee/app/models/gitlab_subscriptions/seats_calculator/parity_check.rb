# frozen_string_literal: true

module GitlabSubscriptions
  class SeatsCalculator
    class ParityCheck
      include Gitlab::Utils::StrongMemoize

      SAMPLE_SIZE = 10

      def initialize(namespace, billed_user_ids:)
        @namespace = namespace
        @billed_user_ids = billed_user_ids
      end

      def result
        return summary unless namespace.group_namespace?

        summary.merge(
          billable_total_difference: click_house_billable_total - production_billable_total,
          direct_memberships: direct_memberships,
          project_group_links: project_group_links,
          group_group_links: group_group_links
        ).compact
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(e, Labkit::Fields::GL_ROOT_NAMESPACE_ID => namespace.id)

        production_summary.merge(Labkit::Fields::ERROR_TYPE => e.class.name)
      end

      private

      attr_reader :namespace, :billed_user_ids

      def summary
        production_summary.merge(click_house_billable_total: click_house_billable_total)
      end

      def production_summary
        {
          Labkit::Fields::GL_ROOT_NAMESPACE_ID => namespace.id,
          namespace_type: namespace.type,
          plan_name: namespace.actual_plan_name,
          Labkit::Fields::GL_ORGANIZATION_ID => namespace.organization_id,
          production_billable_total: production_billable_total
        }
      end

      def production_billable_total
        billed_user_ids[:user_ids].size
      end

      def click_house_billable_total
        seats_calculator.user_ids_by_seat_type[:billable_user_ids].size
      end
      strong_memoize_attr :click_house_billable_total

      def direct_memberships
        user_ids_mismatch(
          production_user_ids: billed_user_ids[:group_member_user_ids] | billed_user_ids[:project_member_user_ids],
          click_house_user_ids: click_house_billable_user_ids(:direct_memberships)
        )
      end

      def project_group_links
        user_ids_mismatch(
          production_user_ids: billed_user_ids[:shared_project_user_ids],
          click_house_user_ids: click_house_billable_user_ids(:project_group_links)
        )
      end

      def group_group_links
        user_ids_mismatch(
          production_user_ids: billed_user_ids[:shared_group_user_ids],
          click_house_user_ids: click_house_billable_user_ids(:group_group_links)
        )
      end

      def user_ids_mismatch(production_user_ids:, click_house_user_ids:)
        missing_user_ids = production_user_ids - click_house_user_ids
        extra_user_ids = click_house_user_ids - production_user_ids

        return if missing_user_ids.empty? && extra_user_ids.empty?

        {
          missing_from_click_house_count: missing_user_ids.size,
          extra_in_click_house_count: extra_user_ids.size,
          missing_from_click_house_user_ids: missing_user_ids.sample(SAMPLE_SIZE),
          extra_in_click_house_user_ids: extra_user_ids.sample(SAMPLE_SIZE)
        }
      end

      def click_house_billable_user_ids(membership_type)
        seats = seats_calculator.user_ids_by_membership_type[membership_type]

        seats[:base_seat_user_ids] | seats[:planner_seat_user_ids]
      end

      def seats_calculator
        SeatsCalculator.new(namespace)
      end
      strong_memoize_attr :seats_calculator
    end
  end
end
