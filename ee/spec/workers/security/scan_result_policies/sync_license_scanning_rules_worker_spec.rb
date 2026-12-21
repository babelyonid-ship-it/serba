# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanResultPolicies::SyncLicenseScanningRulesWorker, feature_category: :security_policy_management do
  describe '.perform_async_for' do
    include ProjectForksHelper

    let_it_be(:project) { create(:project) }
    let_it_be(:pipeline) { create(:ee_ci_pipeline, project: project) }

    subject(:enqueue) { described_class.perform_async_for(pipeline) }

    shared_examples 'enqueues the worker' do
      it 'enqueues the worker for the pipeline' do
        expect(described_class).to receive(:perform_async).with(pipeline.id)

        enqueue
      end
    end

    shared_examples 'does not enqueue the worker' do
      it 'does not enqueue the worker' do
        expect(described_class).not_to receive(:perform_async)

        enqueue
      end
    end

    context 'when the project has a license_finding approval policy rule' do
      let_it_be_with_reload(:rule) { create(:approval_policy_rule, :license_finding) }

      before_all do
        create(:approval_policy_rule_project_link, project: project, approval_policy_rule: rule)
      end

      it_behaves_like 'enqueues the worker'

      context 'when the rule is deleted' do
        before do
          rule.update!(rule_index: -1)
        end

        it_behaves_like 'does not enqueue the worker'
      end

      context 'when license_scanning_rules_dedicated_worker is disabled' do
        before do
          stub_feature_flags(license_scanning_rules_dedicated_worker: false)
        end

        it_behaves_like 'does not enqueue the worker'
      end
    end

    context 'when the project only has a scan_finding approval policy rule' do
      before do
        create(:approval_policy_rule_project_link, project: project,
          approval_policy_rule: create(:approval_policy_rule, :scan_finding))
      end

      it_behaves_like 'does not enqueue the worker'
    end

    context 'when only another project has a license_finding approval policy rule' do
      before do
        create(:approval_policy_rule_project_link, project: create(:project),
          approval_policy_rule: create(:approval_policy_rule, :license_finding))
      end

      it_behaves_like 'does not enqueue the worker'
    end

    context 'when the project has no approval policy rules but belongs to a fork network' do
      let(:fork) { fork_project(create(:project)) }
      let(:pipeline) { create(:ee_ci_pipeline, project: fork) }

      it_behaves_like 'enqueues the worker'
    end
  end

  describe '.cached_license_rules?', :request_store do
    let_it_be(:project) { create(:project) }

    it 'queries the approval policy rules once per request for the same project' do
      queries = ActiveRecord::QueryRecorder.new do
        2.times { described_class.cached_license_rules?(project) }
      end

      expect(queries.log.grep(/FROM "approval_policy_rules"/).count).to eq(1)
    end

    it 'checks each project separately' do
      other_project = create(:project)

      expect(described_class.cached_license_rules?(project)).to be(false)

      create(:approval_policy_rule_project_link, project: other_project,
        approval_policy_rule: create(:approval_policy_rule, :license_finding))

      expect(described_class.cached_license_rules?(other_project)).to be(true)
    end
  end

  describe '#perform' do
    subject(:perform) { described_class.new.perform(pipeline_id) }

    let_it_be(:pipeline) { create(:ee_ci_pipeline) }

    let(:pipeline_id) { pipeline.id }

    it 'evaluates the license_scanning rules of the pipeline' do
      expect(Security::SyncLicenseScanningRulesService).to receive(:execute).with(pipeline)

      perform
    end

    context 'when the pipeline does not exist' do
      let(:pipeline_id) { non_existing_record_id }

      it 'does not evaluate rules' do
        expect(Security::SyncLicenseScanningRulesService).not_to receive(:execute)

        perform
      end
    end

    it_behaves_like 'an idempotent worker' do
      let(:job_args) { [pipeline.id] }
    end
  end

  describe 'database health deferral' do
    subject(:attrs) { described_class.database_health_check_attrs }

    it 'defers on the approval rules table of the main database by one minute' do
      expect(attrs).to include(
        gitlab_schema: :gitlab_main, tables: [:approval_merge_request_rules], delay_by: 1.minute)
    end

    it 'defers on every default indicator except the WAL archive queue' do
      expect(attrs[:indicators]).to contain_exactly(
        Gitlab::Database::HealthStatus::Indicators::AutovacuumActiveOnTable,
        Gitlab::Database::HealthStatus::Indicators::PatroniApdex,
        Gitlab::Database::HealthStatus::Indicators::WalRate)
    end
  end
end
