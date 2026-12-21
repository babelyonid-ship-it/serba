# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::Storage::RootSize, :saas, feature_category: :consumables_cost_management do
  include NamespaceStorageHelpers
  using RSpec::Parameterized::TableSyntax

  let(:namespace) { create(:group) }
  let(:current_size) { 50.megabytes }
  let(:model) { described_class.new(namespace) }
  let(:create_statistics) do
    create(:namespace_root_storage_statistics, namespace: namespace, storage_size: current_size)
  end

  let!(:subscription) { create(:gitlab_subscription, namespace: namespace, hosted_plan: ultimate_plan) }

  let_it_be_with_reload(:ultimate_plan) { create(:ultimate_plan) }
  let_it_be_with_reload(:plan_limits) { create(:plan_limits, plan: ultimate_plan) }
  let_it_be(:free_plan) { create(:free_plan) }

  before do
    create_statistics
    set_enforcement_limit(namespace, megabytes: 100)
  end

  # `namespace` becomes the nominated group, so the top-level subscription and statistics belong to it.
  shared_context 'with an Organization billed through the namespace' do
    # Setup resolves each group's plan through the Organization before its subscription exists, and the
    # group objects memoize that answer, so build RootSize from fresh records.
    let(:model) { fresh_root_size(namespace) }
    let(:organization) { create(:organization) }
    let(:namespace) { create(:group, organization: organization) }
    let(:other_group) { create(:group, organization: organization) }
    let(:current_size) { 3.gigabytes }
    let(:other_group_statistics) do
      create(:namespace_root_storage_statistics, namespace: other_group, storage_size: 4.gigabytes)
    end

    before do
      create(:organization_gitlab_subscription, organization: organization, gitlab_subscription: subscription)
      create(:gitlab_subscription, namespace: other_group, hosted_plan: free_plan)
      create(:plan_limits, plan: free_plan, enforcement_limit: 1_024, storage_size_limit: 2_048)
      other_group_statistics

      set_enforcement_limit(namespace, megabytes: 10_240)
      namespace.update!(additional_purchased_storage_size: 5_120)
      other_group.update!(additional_purchased_storage_size: 512)
    end
  end

  shared_context 'with a group in the default Organization' do
    # rubocop:disable Gitlab/RSpec/AvoidCreateDefaultOrganization -- exercising the default Organization short-circuit
    let_it_be(:default_organization) { create(:organization, :default) }
    # rubocop:enable Gitlab/RSpec/AvoidCreateDefaultOrganization
    let(:namespace) { create(:group, organization: default_organization) }
  end

  describe '#above_size_limit?' do
    subject(:above_size_limit?) { model.above_size_limit? }

    context 'when limit enforcement is off' do
      let(:current_size) { 101.megabytes }

      before do
        allow(model).to receive(:enforce_limit?).and_return(false)
      end

      it { is_expected.to be(false) }
    end

    context 'when limit enforcement is on' do
      before do
        allow(model).to receive(:enforce_limit?).and_return(true)
      end

      context 'when limit is 0' do
        before do
          set_enforcement_limit(namespace, megabytes: 0)
          namespace.update!(additional_purchased_storage_size: 0)
        end

        it { is_expected.to be(false) }
      end

      context 'when below limit' do
        it { is_expected.to be(false) }
      end

      context 'when above limit', :use_clean_rails_memory_store_caching do
        let(:current_size) { 101.megabytes }

        let(:namespace_limit) { namespace.namespace_limit }

        it { is_expected.to be(true) }

        context 'when tracking the first enforcement for a namespace' do
          context 'when the namespace has never been above the limit before', :freeze_time do
            it 'updates the first_enforced_at timestamp' do
              expect { above_size_limit? }.to change { namespace_limit.first_enforced_at }

              namespace_limit.reload

              expect(namespace_limit.first_enforced_at).to be_like_time(Time.current)
            end

            context 'when cache exists' do
              before do
                above_size_limit?
              end

              it 'does not update the database' do
                namespace_limit.update!(first_enforced_at: nil)

                expect(namespace_limit).not_to receive(:update)

                expect do
                  expect(above_size_limit?).to be(true)
                end.not_to change { namespace_limit.first_enforced_at }
              end
            end
          end

          context 'when the namespace has been above the limit before' do
            before do
              namespace_limit.update!(first_enforced_at: Time.current)
            end

            context 'with no cache' do
              it 'does not update the timestamp' do
                expect { above_size_limit? }.not_to change { namespace_limit.first_enforced_at }
              end
            end

            context 'when cache exists' do
              before do
                above_size_limit?
              end

              it 'does not update the database' do
                namespace_limit.update!(first_enforced_at: nil)

                expect(namespace_limit).not_to receive(:update)

                expect do
                  expect(above_size_limit?).to be(true)
                end.not_to change { namespace_limit.first_enforced_at }
              end
            end
          end
        end

        context 'when tracking the last enforcement for a namespace' do
          context 'with no cache' do
            it 'updates the last_enforced_at timestamp' do
              expect { above_size_limit? }.to change { namespace_limit.last_enforced_at }
            end
          end

          context 'when cache exists' do
            before do
              above_size_limit?
            end

            it 'does not update the database' do
              expect(namespace_limit).not_to receive(:update)

              expect do
                expect(above_size_limit?).to be(true)
              end.not_to change { namespace_limit.last_enforced_at }
            end
          end
        end
      end
    end

    context 'when the namespace is in an Organization of two top-level groups' do
      include_context 'with an Organization billed through the namespace'

      before do
        allow(model).to receive(:enforce_limit?).and_return(true)
        set_enforcement_limit(namespace, megabytes: 1_024)
      end

      context 'when organization_billing is enabled for the Organization' do
        before do
          stub_feature_flags(organization_billing: organization)
        end

        it 'compares the Organization size with the Organization limit' do
          expect(above_size_limit?).to be(true)
        end
      end

      context 'when organization_billing is disabled' do
        before do
          stub_feature_flags(organization_billing: false)
        end

        it 'compares the group size with the group limit' do
          expect(above_size_limit?).to be(false)
        end
      end
    end
  end

  describe '#usage_ratio' do
    subject { model.usage_ratio }

    it { is_expected.to eq(0.5) }

    context 'when the namespace is in an Organization of two top-level groups' do
      include_context 'with an Organization billed through the namespace'

      let(:model) { fresh_root_size(other_group) }

      context 'when organization_billing is enabled for the Organization' do
        before do
          stub_feature_flags(organization_billing: organization)
        end

        it { is_expected.to eq(7.gigabytes.to_f / 15_872.megabytes) }
      end

      context 'when organization_billing is disabled' do
        before do
          stub_feature_flags(organization_billing: false)
        end

        it { is_expected.to eq(4.gigabytes.to_f / 1_536.megabytes) }
      end
    end

    context 'when limit is 0' do
      before do
        set_enforcement_limit(namespace, megabytes: 0)
      end

      it { is_expected.to eq(0) }
    end

    context 'when there are no root_storage_statistics' do
      let(:create_statistics) { nil }

      it { is_expected.to eq(0) }
    end
  end

  describe '#current_size' do
    subject { model.current_size }

    it { is_expected.to eq(current_size) }

    context 'with cached values', :use_clean_rails_memory_store_caching do
      let(:key) do
        [
          namespace.root_storage_statistics.cache_key_with_version,
          'namespaces',
          namespace.id,
          'root_storage_current_size'
        ]
      end

      it 'caches the value' do
        subject

        expect(Rails.cache.read(key)).to eq(current_size)
      end

      context 'without root_storage_statistics' do
        let(:create_statistics) { nil }
        let(:key) do
          [
            'namespaces',
            namespace.id,
            'root_storage_current_size'
          ]
        end

        it 'caches the value' do
          subject

          expect(Rails.cache.read(key)).to eq(0)
        end
      end
    end

    context 'when it is a subgroup of the namespace' do
      let(:model) { described_class.new(create(:group, parent: namespace)) }

      it { is_expected.to eq(current_size) }
    end

    context 'when there are no root_storage_statistics' do
      let(:create_statistics) { nil }

      it 'returns zero' do
        expect(model.current_size).to eq(0)
      end
    end

    context 'with fork storage sizes' do
      let(:create_statistics) do
        create(:namespace_root_storage_statistics, namespace: namespace, storage_size: 1000,
          public_forks_storage_size: 100)
      end

      before do
        stub_ee_application_setting(check_namespace_plan: true)
        stub_ee_application_setting(namespace_storage_forks_cost_factor: 0.05)
      end

      it 'returns the cost factored storage size' do
        expect(model.current_size).to eq(905)
      end
    end

    context 'when the namespace is in the default Organization' do
      include_context 'with a group in the default Organization'

      it { is_expected.to eq(current_size) }

      it 'does not run extra queries' do
        expect_no_extra_queries_for_default_organization(&:current_size)
      end
    end

    context 'when the namespace is in an Organization of two top-level groups' do
      include_context 'with an Organization billed through the namespace'

      context 'when organization_billing is disabled' do
        before do
          stub_feature_flags(organization_billing: false)
        end

        it 'returns the size of each group' do
          expect(model.current_size).to eq(3.gigabytes)
          expect(fresh_root_size(other_group).current_size).to eq(4.gigabytes)
        end

        context 'with cached values', :use_clean_rails_memory_store_caching do
          it 'caches each group under its own key' do
            model.current_size
            fresh_root_size(other_group).current_size

            expect(Rails.cache.read(current_size_cache_key(create_statistics))).to eq(3.gigabytes)
            expect(Rails.cache.read(current_size_cache_key(other_group_statistics))).to eq(4.gigabytes)
          end
        end
      end

      context 'when organization_billing is enabled for the Organization' do
        before do
          stub_feature_flags(organization_billing: organization)
        end

        it 'returns the size of the Organization for the nominated group' do
          expect(model.current_size).to eq(7.gigabytes)
        end

        it 'returns the size of the Organization for another top-level group' do
          expect(fresh_root_size(other_group).current_size).to eq(7.gigabytes)
        end

        it 'returns the size of the Organization for a subgroup of another top-level group' do
          expect(fresh_root_size(create(:group, parent: other_group)).current_size).to eq(7.gigabytes)
        end

        it 'reads the latest statistics update once per request for the Organization', :request_store do
          # Setup ran in this request store before the Organization was billed, so start the request afresh.
          Gitlab::SafeRequestStore.clear!
          expect(fresh_root_size(namespace).current_size).to eq(7.gigabytes)
          model = fresh_root_size(other_group)

          recorder = ActiveRecord::QueryRecorder.new(skip_cached: false) { model.current_size }

          expect(recorder.log)
            .not_to include(a_string_including('MAX("namespace_root_storage_statistics"."updated_at")'))
        end

        # Plan checks resolve through the Organization's subscription, which is cached per request.
        it 'does not run more queries for each top-level group in the Organization', :request_store do
          # Each measured call is its own request; setup ran in this store before the Organization was billed.
          Gitlab::SafeRequestStore.clear!
          control = ActiveRecord::QueryRecorder.new { fresh_root_size(other_group).current_size }

          third_group = create(:group, organization: organization)
          create(:gitlab_subscription, namespace: third_group, hosted_plan: free_plan)
          create(:namespace_root_storage_statistics, namespace: third_group, storage_size: 1.gigabyte)
          Gitlab::SafeRequestStore.clear!

          expect { expect(fresh_root_size(other_group).current_size).to eq(8.gigabytes) }
            .not_to exceed_query_limit(control)
        end

        context 'with cached values', :use_clean_rails_memory_store_caching do
          it 'does not use the cache key of either group' do
            fresh_root_size(other_group).current_size

            expect(Rails.cache.read(current_size_cache_key(create_statistics))).to be_nil
            expect(Rails.cache.read(current_size_cache_key(other_group_statistics))).to be_nil
          end

          it 'caches the size of the Organization while no statistics change' do
            expect(fresh_root_size(other_group).current_size).to eq(7.gigabytes)

            other_group_statistics.update_column(:storage_size, 5.gigabytes)

            expect(fresh_root_size(namespace).current_size).to eq(7.gigabytes)
          end

          it 'refreshes the size of the Organization when the statistics of another top-level group change' do
            expect(fresh_root_size(namespace).current_size).to eq(7.gigabytes)

            travel_to(1.minute.from_now) do
              other_group_statistics.update!(storage_size: 5.gigabytes)
            end

            expect(fresh_root_size(namespace).current_size).to eq(8.gigabytes)
            expect(fresh_root_size(other_group).current_size).to eq(8.gigabytes)
          end
        end

        context 'when no top-level group in the Organization has statistics yet' do
          let(:create_statistics) { nil }
          let(:other_group_statistics) { nil }

          it 'returns zero' do
            expect(fresh_root_size(other_group).current_size).to eq(0)
          end

          context 'with cached values', :use_clean_rails_memory_store_caching do
            it 'refreshes the size of the Organization once the first statistics are recorded' do
              expect(fresh_root_size(namespace).current_size).to eq(0)

              create(:namespace_root_storage_statistics, namespace: other_group, storage_size: 4.gigabytes)

              expect(fresh_root_size(namespace).current_size).to eq(4.gigabytes)
            end
          end
        end
      end
    end
  end

  describe '#limit' do
    before do
      set_enforcement_limit(namespace, megabytes: 15_000)
    end

    subject { model.limit }

    context 'when there is additional purchased storage and a plan' do
      before do
        namespace.update!(additional_purchased_storage_size: 10_000)
      end

      it { is_expected.to eq(25_000.megabytes) }
    end

    context 'when there is no additionl purchased storage' do
      before do
        namespace.update!(additional_purchased_storage_size: 0)
      end

      it { is_expected.to eq(15_000.megabytes) }
    end

    context 'when there is no additional purchased storage or plan limit set' do
      before do
        set_enforcement_limit(namespace, megabytes: 0)
        namespace.update!(additional_purchased_storage_size: 0)
      end

      it { is_expected.to eq(0) }
    end

    context 'with cached values', :use_clean_rails_memory_store_caching do
      let(:key) do
        [
          namespace.actual_limits.cache_key_with_version,
          'namespaces',
          namespace.id,
          'root_storage_size_limit'
        ]
      end

      before do
        set_enforcement_limit(namespace, megabytes: 70_000)
        namespace.update!(additional_purchased_storage_size: 34_000)
      end

      it 'caches the value' do
        subject

        expect(Rails.cache.read(key)).to eq(104_000.megabytes)
      end
    end

    context 'when the namespace is in the default Organization' do
      include_context 'with a group in the default Organization'

      before do
        namespace.update!(additional_purchased_storage_size: 0)
      end

      it { is_expected.to eq(15_000.megabytes) }

      it 'does not run extra queries' do
        expect_no_extra_queries_for_default_organization(&:limit)
      end
    end

    context 'when the namespace is in an Organization of two top-level groups' do
      include_context 'with an Organization billed through the namespace'

      context 'when organization_billing is disabled' do
        before do
          stub_feature_flags(organization_billing: false)
        end

        it 'returns the plan limit and purchased storage of each group' do
          expect(model.limit).to eq(15_360.megabytes)
          expect(fresh_root_size(other_group).limit).to eq(1_536.megabytes)
        end

        context 'with cached values', :use_clean_rails_memory_store_caching do
          it 'caches each group under its own key' do
            fresh_root_size(other_group).limit

            expect(Rails.cache.read(limit_cache_key(other_group))).to eq(1_536.megabytes)
            expect(Rails.cache.read(limit_cache_key(namespace))).to be_nil
          end
        end
      end

      context 'when organization_billing is enabled for the Organization' do
        before do
          stub_feature_flags(organization_billing: organization)
        end

        it 'returns the nominated group plan limit and the pooled purchased storage for the nominated group' do
          expect(model.limit).to eq(15_872.megabytes)
        end

        it 'returns the nominated group plan limit and the pooled purchased storage for another top-level group' do
          expect(fresh_root_size(other_group).limit).to eq(15_872.megabytes)
        end

        context 'with cached values', :use_clean_rails_memory_store_caching do
          it 'caches the limit of another top-level group under the nominated group pool key' do
            fresh_root_size(other_group).limit

            expect(Rails.cache.read(limit_cache_key(namespace, pool: [namespace, other_group])))
              .to eq(15_872.megabytes)
            expect(Rails.cache.read(limit_cache_key(namespace))).to be_nil
            expect(Rails.cache.read(limit_cache_key(other_group))).to be_nil
          end

          it 'reads the nominated group own limit as soon as the flag is turned off' do
            fresh_root_size(namespace).limit

            stub_feature_flags(organization_billing: false)

            expect(fresh_root_size(namespace).limit).to eq(15_360.megabytes)
          end
        end
      end
    end
  end

  describe '#dashboard_limit' do
    before do
      set_dashboard_limit(namespace, megabytes: 5_120)
    end

    subject(:dashboard_limit) { model.dashboard_limit }

    context 'when there is no additional purchased storage' do
      it 'returns the dashboard limit' do
        expect(dashboard_limit).to eq(5_120.megabytes)
      end
    end

    context 'when there is additional purchased storage' do
      before do
        namespace.update!(additional_purchased_storage_size: 10_240)
      end

      it 'returns the dashboard limit with additional storage' do
        expect(dashboard_limit).to eq(15_360.megabytes)
      end
    end

    context 'with cached values', :use_clean_rails_memory_store_caching do
      let(:key) do
        [
          namespace.actual_limits.cache_key_with_version,
          'namespaces',
          namespace.id,
          'root_dashboard_size_limit'
        ]
      end

      before do
        set_dashboard_limit(namespace, megabytes: 70_000)
        namespace.update!(additional_purchased_storage_size: 34_000)
      end

      it 'caches the value' do
        subject

        expect(Rails.cache.read(key)).to eq(104_000.megabytes)
      end
    end

    context 'when the namespace is in the default Organization' do
      include_context 'with a group in the default Organization'

      it { is_expected.to eq(5_120.megabytes) }

      it 'does not run extra queries' do
        expect_no_extra_queries_for_default_organization(&:dashboard_limit)
      end
    end

    context 'when the namespace is in an Organization of two top-level groups' do
      include_context 'with an Organization billed through the namespace'

      before do
        set_dashboard_limit(namespace, megabytes: 20_480)
      end

      context 'when organization_billing is disabled' do
        before do
          stub_feature_flags(organization_billing: false)
        end

        it 'returns the dashboard limit and purchased storage of each group' do
          expect(model.dashboard_limit).to eq(25_600.megabytes)
          expect(fresh_root_size(other_group).dashboard_limit).to eq(2_560.megabytes)
        end

        context 'with cached values', :use_clean_rails_memory_store_caching do
          it 'caches each group under its own key' do
            fresh_root_size(other_group).dashboard_limit

            expect(Rails.cache.read(dashboard_limit_cache_key(other_group))).to eq(2_560.megabytes)
            expect(Rails.cache.read(dashboard_limit_cache_key(namespace))).to be_nil
          end
        end
      end

      context 'when organization_billing is enabled for the Organization' do
        before do
          stub_feature_flags(organization_billing: organization)
        end

        it 'returns the nominated group dashboard limit and the pooled purchased storage for another top-level group' do
          expect(fresh_root_size(other_group).dashboard_limit).to eq(26_112.megabytes)
        end

        context 'with cached values', :use_clean_rails_memory_store_caching do
          it 'caches the dashboard limit of another top-level group under the nominated group pool key' do
            fresh_root_size(other_group).dashboard_limit

            expect(Rails.cache.read(dashboard_limit_cache_key(namespace, pool: [namespace, other_group])))
              .to eq(26_112.megabytes)
            expect(Rails.cache.read(dashboard_limit_cache_key(namespace))).to be_nil
            expect(Rails.cache.read(dashboard_limit_cache_key(other_group))).to be_nil
          end

          it 'reads the nominated group own dashboard limit as soon as the flag is turned off' do
            fresh_root_size(namespace).dashboard_limit

            stub_feature_flags(organization_billing: false)

            expect(fresh_root_size(namespace).dashboard_limit).to eq(25_600.megabytes)
          end
        end
      end
    end
  end

  describe '#remaining_storage_size' do
    where(:limit, :used, :expected_size) do
      0    | 0    | 0
      0    | 100  | 0
      100  | 0    | 100.megabytes
      100  | 200  | 0
      100  | 70   | 30.megabytes
      100  | 85   | 15.megabytes
      100  | 99   | 1.megabyte
      100  | 100  | 0
      1000 | 971  | 29.megabytes
      8192 | 6144 | 2048.megabytes
      5120 | 3840 | 1280.megabytes
      5120 | 5118 | 2.megabytes
    end

    with_them do
      it 'returns the remaining storage size in bytes' do
        set_enforcement_limit(namespace, megabytes: limit)
        set_used_storage(namespace, megabytes: used)

        expect(model.remaining_storage_size).to eq(expected_size)
      end
    end
  end

  describe '#enforce_limit?' do
    it 'delegates to Namespaces::Storage::NamespaceLimit::Enforcement' do
      expect(::Namespaces::Storage::NamespaceLimit::Enforcement).to receive(:enforce_limit?).with(namespace)

      model.enforce_limit?
    end
  end

  describe '#exceeded_size' do
    before do
      set_enforcement_limit(namespace, megabytes: 100)
    end

    context 'when given a parameter' do
      where(:change_size, :expected_excess_size) do
        150.megabytes | 100.megabytes
        60.megabytes  | 10.megabytes
        51.megabytes  | 1.megabyte
        50.megabytes  | 0
        10.megabytes  | 0
        0             | 0
      end

      with_them do
        it 'returns the size in bytes that the change exceeds the limit' do
          expect(model.exceeded_size(change_size)).to eq(expected_excess_size)
        end
      end
    end

    context 'without a parameter' do
      where(:current_size, :expected_excess_size) do
        0             | 0
        50.megabytes  | 0
        100.megabytes | 0
        101.megabytes | 1.megabyte
        170.megabytes | 70.megabytes
      end

      with_them do
        it 'returns the size in bytes that the current storage size exceeds the limit' do
          expect(model.exceeded_size).to eq(expected_excess_size)
        end
      end
    end
  end

  describe '#changes_will_exceed_size_limit?' do
    let(:project) { build_stubbed(:project, group: namespace) }

    before do
      stub_ee_application_setting(check_namespace_plan: true)
      stub_ee_application_setting(namespace_storage_forks_cost_factor: 0.1)
    end

    context 'when the changes will exceed the size limit' do
      where(:change_size) { [51.megabytes, 60.megabytes, 100.megabytes] }

      with_them do
        it 'returns true' do
          expect(model.changes_will_exceed_size_limit?(change_size, project)).to be(true)
        end
      end
    end

    context 'when the changes will not exceed the size limit' do
      where(:change_size) { [0, 1.megabyte, 40.megabytes, 50.megabytes] }

      with_them do
        it 'returns false' do
          expect(model.changes_will_exceed_size_limit?(change_size, project)).to be(false)
        end
      end
    end

    context 'when the current size exceeds the limit' do
      let(:current_size) { 101.megabytes }

      where(:change_size) { [0, 1.megabyte, 60.megabytes, 100.megabytes] }

      with_them do
        it 'returns true regardless of change_size' do
          expect(model.changes_will_exceed_size_limit?(change_size, project)).to be(true)
        end
      end
    end

    context 'when storage size limit is 0' do
      before do
        set_enforcement_limit(namespace, megabytes: 0)
      end

      it 'returns false' do
        expect(model.changes_will_exceed_size_limit?(120.megabytes, project)).to be(false)
      end
    end

    context 'with a project fork' do
      context 'in a paid namespace' do
        where(:visibility_level) { [:public, :internal, :private] }

        with_them do
          it 'applies a cost factor for forks to the changes size' do
            project_fork = build_fork(visibility_level)

            expect(model.changes_will_exceed_size_limit?(100.megabytes, project_fork)).to be(false)
          end
        end
      end

      context 'in a free namespace' do
        let!(:subscription) { create(:gitlab_subscription, namespace: namespace, hosted_plan: free_plan) }

        where(:visibility_level) { [:public, :internal] }

        with_them do
          it 'applies a cost factor for forks to the changes size' do
            project_fork = build_fork(visibility_level)

            expect(model.changes_will_exceed_size_limit?(100.megabytes, project_fork)).to be(false)
          end
        end

        it 'does not apply a cost factor for forks to the changes size for a private fork' do
          project_fork = build_fork(:private)

          expect(model.changes_will_exceed_size_limit?(100.megabytes, project_fork)).to be(true)
        end
      end
    end
  end

  describe '#enforcement_type' do
    it 'returns :namespace_storage_limit' do
      expect(model.enforcement_type).to eq(:namespace_storage_limit)
    end
  end

  def build_fork(visibility_level)
    project = build_stubbed(:project, group: namespace)
    fork_network = build_stubbed(:fork_network, root_project: project)
    project_fork = build_stubbed(:project, visibility_level, group: namespace, fork_network: fork_network)
    build_stubbed(:fork_network_member, project: project_fork,
      fork_network: fork_network, forked_from_project: project)

    project_fork
  end

  def fresh_root_size(group)
    described_class.new(Namespace.find(group.id))
  end

  def current_size_cache_key(statistics)
    [statistics.cache_key_with_version, 'namespaces', statistics.namespace_id, 'root_storage_current_size']
  end

  def limit_cache_key(group, pool: [])
    [group.actual_limits.cache_key_with_version, 'namespaces', group.id, *pool_key_parts(pool),
      'root_storage_size_limit']
  end

  def dashboard_limit_cache_key(group, pool: [])
    [group.actual_limits.cache_key_with_version, 'namespaces', group.id, *pool_key_parts(pool),
      'root_dashboard_size_limit']
  end

  def pool_key_parts(groups)
    return [] if groups.empty?

    ['pool', OpenSSL::Digest::SHA256.hexdigest(groups.map(&:id).sort.join(','))]
  end

  # @note The control runs today's path, where no Organization billing applies.
  def expect_no_extra_queries_for_default_organization
    control_namespace = Namespace.find(namespace.id)
    allow(control_namespace).to receive(:organization_billing_namespace).and_return(nil)
    control = ActiveRecord::QueryRecorder.new { yield described_class.new(control_namespace) }

    actual_namespace = Namespace.find(namespace.id)

    expect { yield described_class.new(actual_namespace) }.not_to exceed_query_limit(control)
  end
end
