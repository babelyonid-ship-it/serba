# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::EvaluateCachedPackagesService, :clean_gitlab_redis_cache,
  feature_category: :dependency_firewall do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user) }

  let(:lodash) { { ecosystem: 'npm', name: 'lodash', version: '4.17.21' } }
  let(:left_pad) { { ecosystem: 'npm', name: 'left-pad', version: '1.3.0' } }
  let(:packages) { [lodash, left_pad] }
  let(:enforced) { true }

  subject(:result) { described_class.new(project: project, current_user: user, packages: packages).execute }

  def evaluation(outcome, reason: nil)
    ServiceResponse.success(payload: { outcome: outcome, reason: reason })
  end

  def cache_evaluation_counts
    ::Prometheus::Client.registry.get(:gitlab_dependency_firewall_cache_evaluations_total)&.values.to_h
      .transform_values(&:get)
  end

  def stub_evaluation(package, response)
    allow(Security::DependencyFirewall::EvaluatePackageService).to receive(:new)
      .with(hash_including(package.merge(project: project, current_user: user, operation: 'download')))
      .and_return(instance_double(Security::DependencyFirewall::EvaluatePackageService, execute: response))
  end

  before do
    allow(Security::DependencyFirewall::Availability).to receive(:enforced_for?).with(project).and_return(enforced)
  end

  context 'when every package is allowed' do
    before do
      stub_evaluation(lodash, evaluation(:allowed))
      stub_evaluation(left_pad, evaluation(:allowed))
    end

    it 'returns an allowed verdict with no findings' do
      expect(result).to be_success
      expect(result.payload).to eq(outcome: :allowed, evaluated: 2, findings: [])
    end
  end

  context 'when packages have different outcomes' do
    before do
      stub_evaluation(lodash, evaluation(:warned, reason: 'warned by policy'))
      stub_evaluation(left_pad, evaluation(:blocked, reason: 'blocked by policy'))
    end

    it 'reports the most severe outcome and lists the findings' do
      expect(result.payload[:outcome]).to eq(:blocked)
      expect(result.payload[:findings]).to contain_exactly(
        lodash.merge(outcome: :warned, reason: 'warned by policy'),
        left_pad.merge(outcome: :blocked, reason: 'blocked by policy')
      )
    end
  end

  context 'when the same package is listed twice' do
    let(:packages) { [lodash, lodash] }

    it 'evaluates it once' do
      expect(Security::DependencyFirewall::EvaluatePackageService).to receive(:new).once
        .and_return(instance_double(Security::DependencyFirewall::EvaluatePackageService,
          execute: evaluation(:allowed)))

      expect(result.payload[:evaluated]).to eq(1)
    end
  end

  it 'counts its evaluations under the cache endpoint' do
    expect(Security::DependencyFirewall::EvaluatePackageService).to receive(:new).twice
      .with(hash_including(endpoint: 'evaluate_cache'))
      .and_return(instance_double(Security::DependencyFirewall::EvaluatePackageService, execute: evaluation(:allowed)))

    result
  end

  context 'when a package cannot be evaluated' do
    before do
      stub_evaluation(lodash, evaluation(:blocked))
      stub_evaluation(left_pad, ServiceResponse.error(message: 'failed', reason: :evaluation_failed))
    end

    it 'fails instead of returning a partial verdict' do
      expect(result).to be_error
      expect(result.reason).to eq(:evaluation_failed)
    end

    it 'counts no verdict', :prometheus do
      result

      expect(cache_evaluation_counts).to be_empty
    end
  end

  context 'when the first package cannot be evaluated' do
    before do
      stub_evaluation(lodash, ServiceResponse.error(message: 'failed', reason: :evaluation_failed))
    end

    it 'stops without evaluating the remaining packages' do
      expect(Security::DependencyFirewall::EvaluatePackageService).not_to receive(:new)
        .with(hash_including(left_pad))

      expect(result.reason).to eq(:evaluation_failed)
    end
  end

  it 'logs the outcome, package count and duration' do
    stub_evaluation(lodash, evaluation(:allowed))
    stub_evaluation(left_pad, evaluation(:allowed))

    expect(Gitlab::AppJsonLogger).to receive(:info).with(
      hash_including('event' => 'dependency_firewall_cache_evaluation', 'outcome' => 'allowed', 'packages' => 2,
        'evaluation_duration_s' => kind_of(Float))
    )

    result
  end

  context 'when an earlier release stored a per-package allow under the v1 verdict key' do
    let(:packages) { [lodash] }

    def create_policy(name, enforcement_type, rule)
      policy = create(:security_policy, :dependency_firewall_policy, name: name, linked_projects: [project],
        content: { name: name, enabled: true, enforcement_type: enforcement_type, rules: [rule],
                   bypass_settings: { users: [], access_tokens: [] } })

      create(:dependency_firewall_policy_rule, security_policy: policy, rule_index: 0,
        type: Security::DependencyFirewallPolicyRule.types[rule[:type]], content: rule.except(:type))
    end

    def write_v1_allowed_verdict
      policy_state = [*Security::DependencyFirewall::PolicyEvaluator.new(project, user).policy_checksums,
        *Security::DependencyFirewall::Availability.rule_flags(project)]
      coordinate = [Security::DependencyFirewall::EnforcementService::PACKAGE_DOWNLOAD, 'npm', 'lodash', '4.17.21']
      digest = Digest::SHA256.hexdigest([*coordinate, *policy_state].join("\0"))[0, 32]
      verdict = ['a', 1, nil, nil, nil, 'Allowed package download for dependency pkg:npm/lodash@4.17.21',
        { purl: 'pkg:npm/lodash@4.17.21' }]

      Gitlab::Redis::Cache.with do |redis|
        redis.set("dependency_firewall:verdicts:v1:#{project.id}:#{digest}", Gitlab::Json.dump(verdict), ex: 300)
      end
    end

    before do
      create_policy('warn-allow', 'warn',
        { type: 'package_version', allowed: [{ name: 'lodash', version: '4.17.21' }] })
      create_policy('license-block', 'enforced', { type: 'license', denied: [{ name: 'MIT' }] })
      allow_next_instance_of(Security::DependencyFirewall::FetchPackageLicensesService) do |service|
        allow(service).to receive(:execute).and_return([{ name: 'MIT' }])
      end

      write_v1_allowed_verdict
    end

    it 'blocks the package and stores the block', :aggregate_failures do
      stored = Security::DependencyFirewall::CachedPackagesVerdictCache.new(project: project, packages: packages)

      expect(result.payload).to include(outcome: :blocked)
      expect(stored.read.verdict).to include(outcome: :blocked)
    end
  end

  describe 'verdict reuse' do
    let(:service_class) { Security::DependencyFirewall::EvaluatePackageService }
    let(:evaluated_packages) { [] }

    def call(current_user: user, packages: self.packages)
      described_class.new(project: project, current_user: current_user, packages: packages).execute
    end

    def create_policy(bypass_settings:)
      create(:security_policy, :dependency_firewall_policy, linked_projects: [project],
        content: {
          name: 'block copyleft licenses', enabled: true, enforcement_type: 'enforced',
          rules: [{ type: 'license', denied: [{ name: 'NTP License' }] }],
          bypass_settings: bypass_settings
        })
    end

    def reused_verdict?(**args)
      count = evaluated_packages.size
      call(**args)
      evaluated_packages.size == count
    end

    before do
      allow(service_class).to receive(:new) do |**args|
        evaluated_packages << args
        instance_double(service_class, execute: evaluation(:blocked, reason: 'blocked by policy'))
      end
    end

    context 'when the flag is on' do
      it 'evaluates once, then returns the stored verdict', :aggregate_failures do
        first = call

        expect(evaluated_packages.size).to eq(2)
        expect(reused_verdict?).to be(true)
        expect(call.payload).to eq(first.payload)
      end

      it 'reuses the verdict whatever order the packages are listed in' do
        call

        expect(reused_verdict?(packages: packages.reverse)).to be(true)
      end

      it 'shares a verdict between users that no policy bypasses', :aggregate_failures do
        create_policy(bypass_settings: { users: [{ id: build_stubbed(:user).id }], access_tokens: [] })
        call

        expect(reused_verdict?(current_user: build_stubbed(:user))).to be(true)
      end

      context 'when a policy bypasses the user' do
        before do
          create_policy(bypass_settings: { users: [{ id: user.id }] })
        end

        it 'keeps the bypassed verdict apart from everyone else', :aggregate_failures do
          call

          expect(reused_verdict?).to be(true)
          expect(reused_verdict?(current_user: build_stubbed(:user))).to be(false)
        end

        it 'does not serve a bypassed user the verdict of other users', :aggregate_failures do
          call(current_user: build_stubbed(:user))

          expect(reused_verdict?).to be(false)
        end
      end

      context 'when there is no user' do
        before do
          create_policy(bypass_settings: { users: [], access_tokens: [{ id: non_existing_record_id }] })
        end

        it 'shares the verdict with users that no policy bypasses', :aggregate_failures do
          expect(call(current_user: nil)).to be_success

          expect(reused_verdict?(current_user: build_stubbed(:user))).to be(true)
        end
      end

      context 'when only one of several policies lists the access token of the user' do
        let(:token) { create(:personal_access_token, user: user) }

        before do
          create_policy(bypass_settings: { users: [], access_tokens: [{ id: non_existing_record_id }] })
          create_policy(bypass_settings: { users: [], access_tokens: [{ id: token.id }] })
        end

        it 'keeps the verdict of the user apart from everyone else', :aggregate_failures do
          call

          expect(reused_verdict?).to be(true)
          expect(reused_verdict?(current_user: build_stubbed(:user))).to be(false)
        end
      end

      context 'when a policy bypasses the user through an access token' do
        let(:token) { create(:personal_access_token, user: user) }

        before do
          create_policy(bypass_settings: { users: [], access_tokens: [{ id: token.id }] })
        end

        it 'stops serving the bypassed verdict once the token is revoked', :aggregate_failures do
          call
          expect(reused_verdict?).to be(true)

          token.revoke!

          expect(reused_verdict?).to be(false)
        end
      end

      it 'does not share a verdict between package sets' do
        call

        expect(reused_verdict?(packages: [lodash])).to be(false)
      end

      it 'evaluates again when a package metadata checkpoint moves', :aggregate_failures do
        checkpoint = create(:pm_checkpoint, data_type: 'licenses', purl_type: 'npm', version_format: 'v2',
          updated_at: 1.hour.ago)
        call
        expect(reused_verdict?).to be(true)

        checkpoint.update!(sequence: checkpoint.sequence + 1)

        expect(reused_verdict?).to be(false)
      end

      it 'ignores checkpoints of ecosystems outside the package set' do
        checkpoint = create(:pm_checkpoint, data_type: 'licenses', purl_type: 'pypi', version_format: 'v2',
          updated_at: 1.hour.ago)
        call

        checkpoint.update!(sequence: checkpoint.sequence + 1)

        expect(reused_verdict?).to be(true)
      end

      context 'when a checkpoint moved less than the upstream cache lifetime ago' do
        before do
          create(:pm_checkpoint, data_type: 'malware_advisories', purl_type: 'npm', version_format: 'v2',
            updated_at: (described_class::UPSTREAM_CACHE_TTL - 1.minute).ago)
        end

        it 'does not store the verdict, as an upstream cache may still hold older data', :aggregate_failures do
          expect(call).to be_success
          expect(reused_verdict?).to be(false)
        end

        it 'logs that the store was skipped, so it is not mistaken for a new package set' do
          expect(Gitlab::AppJsonLogger).to receive(:info).with(
            hash_including('event' => 'dependency_firewall_cache_evaluation', 'cached' => false,
              'store_skipped' => 'settle_window')
          )

          call
        end
      end

      context 'when the newest checkpoint move is older than the upstream cache lifetime' do
        before do
          create(:pm_checkpoint, data_type: 'malware_advisories', purl_type: 'npm', version_format: 'v2',
            updated_at: (described_class::UPSTREAM_CACHE_TTL + 1.minute).ago)
        end

        it 'stores the verdict' do
          call

          expect(reused_verdict?).to be(true)
        end
      end

      it 'evaluates again when package version rules are switched off', :aggregate_failures do
        call
        expect(reused_verdict?).to be(true)

        stub_feature_flags(dependency_firewall_package_version: false)

        expect(reused_verdict?).to be(false)
      end

      it 'evaluates again when the definition of a policy changes', :aggregate_failures do
        policy = create(:security_policy, :dependency_firewall_policy, linked_projects: [project])
        call
        expect(reused_verdict?).to be(true)

        policy.update!(checksum: 'edited-definition')

        expect(reused_verdict?).to be(false)
      end

      it 'evaluates again when a policy is switched off', :aggregate_failures do
        policy = create(:security_policy, :dependency_firewall_policy, linked_projects: [project])
        call
        expect(reused_verdict?).to be(true)

        policy.update!(enabled: false)

        expect(reused_verdict?).to be(false)
      end

      it 'does not load the policy rules while age rules are switched off' do
        create(:security_policy, :dependency_firewall_policy, linked_projects: [project])
        stub_feature_flags(dependency_firewall_age_rule: false)

        queries = ActiveRecord::QueryRecorder.new { call }.log

        expect(queries.grep(/dependency_firewall_policy_rules/)).to be_empty
      end

      it 'does not store a verdict when a package cannot be evaluated', :aggregate_failures do
        allow(service_class).to receive(:new).and_return(
          instance_double(service_class, execute: ServiceResponse.error(message: 'failed', reason: :evaluation_failed))
        )
        expect(call).to be_error

        allow(service_class).to receive(:new).and_return(
          instance_double(service_class, execute: evaluation(:allowed))
        )

        expect(call.payload[:outcome]).to eq(:allowed)
      end

      it 'evaluates and still returns a verdict when Redis is unavailable', :aggregate_failures do
        allow(Gitlab::Redis::Cache).to receive(:with).and_raise(Redis::CannotConnectError)

        expect(call).to be_success
        expect(reused_verdict?).to be(false)
      end

      it 'logs why the verdict was not reused' do
        expect(Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including('event' => 'dependency_firewall_cache_evaluation', 'cached' => false,
            'miss_reason' => 'no_cached_verdict')
        )

        call
      end

      it 'logs a reused verdict' do
        call

        expect(Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including('event' => 'dependency_firewall_cache_evaluation', 'cached' => true, 'miss_reason' => nil)
        )

        call
      end

      it 'counts the verdict under its outcome and whether it was reused', :prometheus do
        2.times { call }

        expect(cache_evaluation_counts).to eq(
          { outcome: 'blocked', cached: 'false' } => 1.0,
          { outcome: 'blocked', cached: 'true' } => 1.0
        )
      end
    end

    context 'when an age rule applies' do
      let(:age_rule) { instance_double(Security::DependencyFirewallPolicies::Rule, age_rule?: true) }

      before do
        create_policy(bypass_settings: { users: [], access_tokens: [] })

        allow(Security::DependencyFirewallPolicies::DependencyFirewallPolicy).to receive(:new)
          .and_wrap_original do |original, *args|
            original.call(*args).tap { |policy| allow(policy).to receive(:rules).and_return([age_rule]) }
          end
      end

      it 'evaluates every call and stores no verdict', :aggregate_failures do
        expect(Security::DependencyFirewall::CachedPackagesVerdictCache).not_to receive(:new)

        2.times { call }

        expect(evaluated_packages.size).to eq(4)
      end

      it 'logs age_rule as the reason' do
        expect(Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including('event' => 'dependency_firewall_cache_evaluation', 'cached' => false,
            'miss_reason' => 'age_rule')
        )

        call
      end

      context 'when age rules are switched off' do
        before do
          stub_feature_flags(dependency_firewall_age_rule: false)
        end

        it 'ignores them and reuses the verdict' do
          call

          expect(reused_verdict?).to be(true)
        end
      end
    end

    describe 'queries on a reused verdict' do
      def reuse_query_count(packages:)
        call(packages: packages)
        evaluated_before = evaluated_packages.size

        count = ActiveRecord::QueryRecorder.new { call(packages: packages) }.count

        expect(evaluated_packages.size).to eq(evaluated_before)
        count
      end

      def create_token_policy(token_id)
        create_policy(bypass_settings: { users: [], access_tokens: [{ id: token_id }] })
      end

      it 'does not grow with the number of packages or policies that list access tokens', :aggregate_failures do
        create_token_policy(non_existing_record_id)
        few = reuse_query_count(packages: [lodash])

        [non_existing_record_id - 1, non_existing_record_id - 2].each { |token_id| create_token_policy(token_id) }
        many_packages = Array.new(20) { |i| { ecosystem: 'npm', name: "pkg-#{i}", version: '1.0.0' } }

        expect(reuse_query_count(packages: many_packages)).to be <= few
      end
    end

    context 'when the flag is enabled for the top-level group only' do
      let_it_be(:top_level_group) { create(:group) }
      let_it_be(:project) { create(:project, group: create(:group, parent: top_level_group)) }

      before do
        stub_feature_flags(dependency_firewall_cache_verdict_reuse: top_level_group)
      end

      it 'reuses the verdict for a project in a subgroup' do
        call

        expect(reused_verdict?).to be(true)
      end
    end

    context 'when the flag is off' do
      before do
        stub_feature_flags(dependency_firewall_cache_verdict_reuse: false)
      end

      it 'evaluates every call and does not use Redis', :aggregate_failures do
        expect(Security::DependencyFirewall::CachedPackagesVerdictCache).not_to receive(:new)

        2.times { call }

        expect(evaluated_packages.size).to eq(4)
      end
    end
  end

  context 'when the firewall is not enforced for the project' do
    let(:enforced) { false }

    it 'returns not_enforced' do
      expect(result.reason).to eq(:not_enforced)
    end
  end

  describe 'package validation' do
    using RSpec::Parameterized::TableSyntax

    where(:case_name, :packages) do
      'no packages'          | []
      'a blank name'         | [{ ecosystem: 'npm', name: '', version: '1.0.0' }]
      'a blank version'      | [{ ecosystem: 'npm', name: 'lodash', version: '' }]
      'a name over 255 characters' | [{ ecosystem: 'npm', name: 'a' * 256, version: '1.0.0' }]
      'a version over 255 characters' | [{ ecosystem: 'npm', name: 'lodash', version: '1' * 256 }]
      'an unknown ecosystem' | [{ ecosystem: 'cobol', name: 'lodash', version: '1.0.0' }]
    end

    with_them do
      it 'returns invalid_packages' do
        expect(result.reason).to eq(:invalid_packages)
      end
    end

    context 'with more packages than the limit' do
      let(:packages) do
        Array.new(described_class::MAX_PACKAGES + 1) { |i| { ecosystem: 'npm', name: "pkg-#{i}", version: '1.0.0' } }
      end

      it 'returns invalid_packages' do
        expect(result.reason).to eq(:invalid_packages)
      end
    end
  end
end
