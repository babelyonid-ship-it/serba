# frozen_string_literal: true

return if Rails.env.production?

namespace :gitlab do
  namespace :rate_limits do
    desc 'GitLab | Rate limits | Print a CSV of endpoints and the specific rate limits that apply to them'
    task endpoints_report: :environment do
      require_relative '../../../tooling/lib/tooling/rate_limit/endpoints_report'

      report = Tooling::RateLimit::EndpointsReport.new

      puts report.to_csv
      warn report.summary
    end
  end
end
