# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::GitEgressLimit, feature_category: :source_code_management do
  describe '.for_project' do
    let_it_be(:group) { create(:group) }
    let_it_be(:subgroup) { create(:group, parent: group) }
    let_it_be(:project) { create(:project, namespace: subgroup) }

    # Just before a month ends, and already the next month in the instance's zone below, so the period can only
    # come out as December if it is the UTC month the token is issued in.
    let(:issued_at) { Time.utc(2026, 12, 31, 23, 59, 30) }

    # A fresh copy: the let_it_be group would otherwise keep one example's gitlab_subscription cached for the next.
    subject(:limit) do
      Time.use_zone('Pacific/Kiritimati') do
        travel_to(issued_at) { described_class.for_project(Project.find(project.id)) }
      end
    end

    it 'returns nil when the plan has no limit, the default' do
      expect(limit).to be_nil
    end

    it "returns the default plan's limit for the top-level group on GitLab Self-Managed" do
      create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes, git_egress_limit_mode: 'hard')

      expect(limit).to eq(limit_bytes: 10.gigabytes, mode: 'hard', period: '2026-12')
    end

    it 'defaults the mode to log when the plan does not set one' do
      create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes)

      expect(limit).to eq(limit_bytes: 10.gigabytes, mode: 'log', period: '2026-12')
    end

    context 'when issued just after a month starts in UTC' do
      let(:issued_at) { Time.utc(2027, 1, 1, 0, 0, 30) }

      it 'uses the new month as the period' do
        create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes)

        expect(limit[:period]).to eq('2027-01')
      end
    end

    context 'on GitLab.com', :saas_gitlab_com_subscriptions, :request_store do
      before_all do
        create(:plan_limits, :free_plan, git_egress_bytes_per_month: 10.gigabytes, git_egress_limit_mode: 'hard')
        create(:plan_limits, :premium_plan, git_egress_bytes_per_month: 0)
      end

      it "returns the limit of the top-level group's plan" do
        expect(limit).to eq(limit_bytes: 10.gigabytes, mode: 'hard', period: '2026-12')
      end

      it 'returns nil for a plan with no limit' do
        create(:gitlab_subscription, :premium, namespace: group)

        expect(limit).to be_nil
      end
    end
  end

  describe '.call_metadata' do
    let_it_be(:group) { create(:group) }
    let_it_be(:project) { create(:project, namespace: create(:group, parent: group)) }

    subject(:call_metadata) { travel_to(Time.utc(2026, 12, 4)) { described_class.call_metadata(project) } }

    it 'returns the limit as string call metadata' do
      create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes, git_egress_limit_mode: 'hard')

      expect(call_metadata).to eq(
        'gitlab-egress-root-namespace-id' => group.id.to_s,
        'gitlab-egress-limit-bytes' => 10.gigabytes.to_s,
        'gitlab-egress-mode' => 'hard',
        'gitlab-egress-period' => '2026-12'
      )
    end

    it 'returns a limit that throttles as mode throttle' do
      create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes, git_egress_limit_mode: 'throttle')

      expect(call_metadata).to include('gitlab-egress-mode' => 'throttle')
    end

    it 'returns nothing when the plan has no limit' do
      expect(call_metadata).to eq({})
    end

    it 'returns nothing without a project' do
      expect(described_class.call_metadata(nil)).to eq({})
    end

    it 'returns a limit that only logs as mode log' do
      create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes)

      expect(call_metadata).to include('gitlab-egress-mode' => 'log')
    end

    context 'when git_egress_hard_limit is enabled only for the root namespace' do
      before do
        stub_feature_flags(git_egress_hard_limit: group)
      end

      it 'returns the limit for a project in a subgroup' do
        create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes)

        expect(call_metadata).to include('gitlab-egress-root-namespace-id' => group.id.to_s)
      end
    end

    context 'when git_egress_hard_limit is disabled' do
      before do
        stub_feature_flags(git_egress_hard_limit: false)
      end

      it 'returns nothing, even for a plan with a limit' do
        create(:plan_limits, :default_plan, git_egress_bytes_per_month: 10.gigabytes)

        expect(call_metadata).to eq({})
      end
    end
  end
end
