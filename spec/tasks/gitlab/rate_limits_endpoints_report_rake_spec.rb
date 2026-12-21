# frozen_string_literal: true

require 'spec_helper'
require_relative '../../../tooling/lib/tooling/rate_limit/endpoints_report'

RSpec.describe 'gitlab:rate_limits:endpoints_report', feature_category: :rate_limiting do
  before do
    Rake.application.rake_require 'tasks/gitlab/rate_limits_endpoints_report'

    allow_next_instance_of(Tooling::RateLimit::EndpointsReport) do |report|
      allow(report).to receive_messages(to_csv: "endpoint_id\n", summary: "Endpoints: 1\n")
    end
  end

  it 'prints the CSV on stdout and the summary on stderr' do
    expect { run_rake_task('gitlab:rate_limits:endpoints_report') }
      .to output("endpoint_id\n").to_stdout.and output("Endpoints: 1\n").to_stderr
  end
end
