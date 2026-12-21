# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::CacheCheck::Builder, feature_category: :dependency_firewall do
  include Security::PolicyAvailabilityHelpers

  let_it_be_with_reload(:namespace) { create(:group) }
  let_it_be_with_refind(:project) { create(:project, group: namespace) }
  let_it_be(:policies_repository) { create(:project, group: namespace) }
  let_it_be(:security_orchestration_policy_configuration) do
    create(
      :security_orchestration_policy_configuration,
      project: project,
      security_policy_management_project: policies_repository
    )
  end

  let(:policy_yaml) do
    build(:orchestration_policy_yaml, dependency_firewall_policy: [build(:dependency_firewall_policy, enabled: true)])
  end

  subject(:scripts) { described_class.new(project).scripts }

  before do
    stub_licensed_features(security_orchestration_policies: true)
    stub_feature_flags(dependency_firewall_cache_check_injection: project,
      dependency_firewall_cache_evaluation: namespace)
    allow(::Security::DependencyFirewall::Availability).to receive_messages(
      access_enabled?: true, accessible_for?: true, enforced_for?: true
    )
    allow_next_instance_of(Repository, anything, anything, anything) do |repository|
      allow(repository).to receive(:blob_data_at).and_return(policy_yaml)
    end
  end

  it 'prepends only the cache check, and has nothing to say after the job' do
    expect(scripts).to eq(before_script: [described_class::SCRIPT])
  end

  it 'does not use the job proxy' do
    expect(scripts[:before_script].join).not_to include('job-proxy')
  end

  context 'when the job proxy is off' do
    before do
      stub_feature_flags(dependency_firewall_native_enablement_proxy: false)
    end

    it 'still injects the check' do
      expect(scripts).to be_present
    end
  end

  context 'when dependency_firewall_cache_check_injection is off' do
    before do
      stub_feature_flags(dependency_firewall_cache_check_injection: false,
        dependency_firewall_cache_evaluation: namespace)
    end

    it { is_expected.to be_nil }
  end

  context 'when dependency_firewall_cache_evaluation is off' do
    before do
      stub_feature_flags(dependency_firewall_cache_check_injection: project,
        dependency_firewall_cache_evaluation: false)
    end

    it { is_expected.to be_nil }
  end

  context 'when dependency_firewall_cache_evaluation is on only for the project' do
    before do
      stub_feature_flags(dependency_firewall_cache_check_injection: project,
        dependency_firewall_cache_evaluation: project)
    end

    it 'is left out, since the endpoint checks the root ancestor' do
      expect(scripts).to be_nil
    end
  end

  context 'when the root group is monitoring the dependency firewall' do
    before do
      allow(::Security::DependencyFirewall::Availability).to receive(:accessible_for?).and_call_original
      allow(::Security::DependencyFirewall::Availability).to receive(:enforced_for?).and_call_original
      stub_dependency_firewall_monitoring(namespace, security_orchestration_policies: true)
    end

    it 'adds nothing, since nothing may block a job while monitoring' do
      expect(scripts).to be_nil
    end
  end

  context 'when the dependency firewall is not accessible' do
    before do
      allow(::Security::DependencyFirewall::Availability).to receive(:accessible_for?).and_return(false)
    end

    it { is_expected.to be_nil }
  end

  context 'when no dependency firewall policy applies' do
    let(:policy_yaml) do
      build(:orchestration_policy_yaml,
        dependency_firewall_policy: [build(:dependency_firewall_policy, enabled: false)])
    end

    it { is_expected.to be_nil }
  end
end
