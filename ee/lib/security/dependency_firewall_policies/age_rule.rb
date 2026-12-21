# frozen_string_literal: true

module Security
  module DependencyFirewallPolicies
    class AgeRule < Rule
      # package_unknown wins over age_unknown: https://gitlab.com/gitlab-org/gitlab/-/work_items/643874#note_4425780307
      UNKNOWN_DATE_CASES = [REASON_PACKAGE_UNKNOWN, REASON_AGE_UNKNOWN].freeze
      UNKNOWN_DATE_REASONS = { unknown: 'release date unknown', sync_pending: 'release dates are still syncing' }.freeze

      # @todo Revisit the allow when no limit covers the package type: https://gitlab.com/gitlab-org/gitlab/-/work_items/645547
      def apply(package, metadata: {})
        return unless age_rule?
        return if package[:version].blank?

        min_age = min_age_for(package[:purl_type])
        return result(ACTION_ALLOWED) unless min_age

        release_date = metadata[:release_date]
        return unknown_date_result(release_date, min_age, metadata) unless release_date&.known?
        return result(ACTION_ALLOWED) unless release_date.too_new?(min_age)

        result(ACTION_DENIED, details: too_new_details(release_date.published_at, min_age))
      end

      # @note Public so the evaluate_cache verdict reuse can read the same limit:
      #   https://gitlab.com/gitlab-org/gitlab/-/work_items/645252
      def min_age_for(purl_type)
        entry = denied.find { |limit| limit[:purl_type] == purl_type } ||
          denied.find { |limit| limit[:purl_type].blank? }

        entry && entry[:newer_than].days
      end

      private

      def unknown_date_result(release_date, min_age, metadata)
        fallback = fallback_result(result(ACTION_ALLOWED), metadata, UNKNOWN_DATE_CASES)
        return fallback if fallback[:reason] != REASON_AGE_UNKNOWN || fallback[:action] == ACTION_ALLOWED

        status = release_date&.status == :sync_pending ? :sync_pending : :unknown

        fallback.merge(details: {
          reason: "#{UNKNOWN_DATE_REASONS.fetch(status)} (minimum age #{format_days(min_age)})",
          age: age_details(min_age, status)
        })
      end

      def too_new_details(published_at, min_age)
        allowed_from = published_at + min_age

        {
          reason: "published #{format_time(published_at)}, allowed from #{format_time(allowed_from)} " \
            "(minimum age #{format_days(min_age)})",
          age: age_details(min_age, :found, published_at: published_at, allowed_from: allowed_from)
        }
      end

      def age_details(min_age, status, published_at: nil, allowed_from: nil)
        {
          published_at: published_at&.getutc&.iso8601,
          allowed_from: allowed_from&.getutc&.iso8601,
          min_age_days: min_age.in_days.to_i,
          release_date_status: status.to_s
        }.compact
      end

      def format_time(time)
        time.getutc.strftime('%Y-%m-%d %H:%M UTC')
      end

      def format_days(duration)
        days = duration.in_days.to_i

        "#{days} #{'day'.pluralize(days)}"
      end
    end
  end
end
