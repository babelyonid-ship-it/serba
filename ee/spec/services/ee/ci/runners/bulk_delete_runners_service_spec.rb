# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Ci::Runners::BulkDeleteRunnersService, '#execute', feature_category: :fleet_visibility do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:current_user) { create(:admin) }

  subject(:execute) { described_class.new(runners: runners, current_user: current_user).execute }

  shared_examples 'a service that logs an audit event' do
    let!(:expected_runners) { runners.to_a }

    it 'logs an audit event with the scope of the current user', :aggregate_failures do
      # The service reloads the runners with an unordered id_in query, so the
      # audit details can list them in any order.
      expected_errors =
        expected_runners.filter_map { |runner| runner.errors.full_messages.presence }.join(', ').presence
      expected_pairs = expected_runners.map { |runner| [runner.id, runner.short_sha] }

      expect(::Gitlab::Audit::Auditor).to receive(:audit) do |audit_args|
        expect(audit_args).to match(
          name: 'ci_runners_bulk_deleted',
          author: current_user,
          scope: current_user,
          target: an_instance_of(::Gitlab::Audit::NullTarget),
          message: a_string_starting_with('Deleted CI runners in bulk.'),
          details: match(errors: expected_errors, runner_ids: anything, runner_short_shas: anything)
        )

        details = audit_args.fetch(:details)

        expect(details[:runner_short_shas].size).to eq(details[:runner_ids].size)
        expect(details[:runner_ids].zip(details[:runner_short_shas])).to match_array(expected_pairs)
      end

      execute
    end
  end

  context 'when user is allowed to delete runners', :enable_admin_mode do
    context 'on an instance runner' do
      let!(:instance_runners) { create_list(:ci_runner, 3) }
      let(:runners) { Ci::Runner.id_in(instance_runners.map(&:id).take(2)) }

      it_behaves_like 'a service that logs an audit event'
    end

    context 'on a group runner' do
      let!(:group_runners) { create_list(:ci_runner, 2, :group, groups: [group]) }
      let(:runners) { Ci::Runner.group_type }

      it_behaves_like 'a service that logs an audit event'
    end

    context 'on a project runner' do
      let!(:project_runners) { create_list(:ci_runner, 2, :project, projects: [project]) }
      let(:runners) { Ci::Runner.project_type }

      it_behaves_like 'a service that logs an audit event'
    end
  end
end
