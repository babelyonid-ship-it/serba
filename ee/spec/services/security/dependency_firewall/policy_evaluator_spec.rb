# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::PolicyEvaluator, feature_category: :dependency_firewall do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user) }
  let_it_be(:policy_config) { create(:security_orchestration_policy_configuration, project: project) }

  let(:name) { 'lodash' }
  let(:purl_type) { 'npm' }
  let(:version) { '4.17.21' }
  let(:licenses) { ['MIT'] }
  let(:malicious_packages) { [] }
  let(:license_coverage) { nil }

  let(:denied_mit_rule) { { type: 'license', denied: [{ name: 'MIT' }] } }
  let(:allowed_mit_rule) { { type: 'license', allowed: [{ name: 'MIT' }] } }
  let(:denied_malicious_rule) { { type: 'malicious', denied: [{ is_malicious: true }] } }

  subject(:result) do
    described_class.new(project, user).evaluate(name,
      purl_type: purl_type, version: version, licenses: licenses, license_coverage: license_coverage,
      malicious_packages: malicious_packages)
  end

  before do
    stub_feature_flags(dependency_firewall_access: true)
  end

  # Creates a valid Security::Policy record for the dependency_firewall_policy type and links it
  # to the project via security_policy_project_links so project.security_policies finds it.
  # policy_index must be unique per (policy_config, type) within a single test example.
  def create_firewall_policy(
    name:, rules:, bypass_settings: { users: [], access_tokens: [] },
    enforcement_type: 'enforced', policy_index: 0, config: policy_config, linked_project: project,
    fallback_behavior: nil)
    policy = create(:security_policy, :dependency_firewall_policy,
      security_orchestration_policy_configuration: config,
      name: name,
      policy_index: policy_index,
      linked_projects: [linked_project],
      content: {
        name: name,
        enabled: true,
        enforcement_type: enforcement_type,
        rules: rules,
        bypass_settings: bypass_settings,
        fallback_behavior: fallback_behavior
      }.compact)

    Array.wrap(policy.content&.deep_symbolize_keys&.dig(:rules)).each_with_index do |rule_hash, index|
      create(:dependency_firewall_policy_rule,
        security_policy: policy,
        rule_index: index,
        type: Security::DependencyFirewallPolicyRule.types[rule_hash[:type]],
        content: rule_hash.except(:type))
    end

    policy
  end

  describe '#evaluate' do
    context 'when policies are empty' do
      it 'reports that no policy was evaluated' do
        expect(result).to match_array([{ action: :allowed, reason: :no_policies }])
      end
    end

    # One policy shared by both cases, so the only difference is the soft delete. Without the
    # first case, a policy that stopped evaluating for some other reason would still report
    # :no_rules and the second assertion would pass for the wrong reason.
    context 'with a linked policy' do
      let!(:policy) { create_firewall_policy(name: 'fw-policy', rules: [denied_mit_rule]) }

      it 'evaluates its rules' do
        expect(result).to match_array([{ action: :denied, reason: :evaluation, matched_rule: anything,
                                         matched_rules: anything, policy_name: 'fw-policy',
                                         security_policy: policy }])
      end

      context 'when every rule is soft-deleted' do
        before do
          policy.dependency_firewall_policy_rules.update_all(rule_index: -1)
        end

        it 'reports that no rule was evaluated rather than that no rule matched' do
          expect(result).to match_array([
            { action: :allowed, reason: :no_rules, policy_name: 'fw-policy', security_policy: policy }
          ])
        end
      end
    end

    context 'when a linked policy sets fallback_behavior and dependency_firewall_fallback_behavior is disabled' do
      let(:rule) { allowed_mit_rule }
      let(:license_coverage) do
        { package_found: false, version_found: false, version_parseable: false, license_known: false }
      end

      let!(:policy) do
        create_firewall_policy(name: 'fw-policy', rules: [rule], fallback_behavior: {
          package_unknown: 'block', version_unknown: 'block', license_unknown: 'block', evaluation_failed: 'block'
        })
      end

      before do
        stub_feature_flags(dependency_firewall_fallback_behavior: false)
      end

      it 'allows the package as it did before fallback_behavior' do
        expect(result).to match_array([
          { action: :allowed, reason: :evaluation, policy_name: 'fw-policy', security_policy: policy }
        ])
      end
    end

    context 'when package metadata is missing' do
      using RSpec::Parameterized::TableSyntax

      let(:licenses) { [] }
      let(:coverages) do
        {
          package_unknown: { package_found: false, version_found: false, version_parseable: false,
                             license_known: false },
          version_unknown: { package_found: true, version_found: false, version_parseable: true, license_known: true },
          license_unknown: { package_found: true, version_found: true, version_parseable: true, license_known: false }
        }
      end

      let(:license_coverage) { coverages.fetch(fallback_case) }
      let(:rules) { { 'license' => denied_mit_rule, 'malicious' => denied_malicious_rule } }

      before do
        other_setting = setting == 'allow' ? 'block' : 'allow'
        fallback_behavior = coverages.keys.index_with { other_setting }.merge(fallback_case => setting)

        create_firewall_policy(name: 'fallback-policy', rules: [rules.fetch(rule_type)],
          enforcement_type: enforcement_type, fallback_behavior: fallback_behavior)
      end

      where(:fallback_case, :rule_type, :setting, :enforcement_type,
        :action, :matched_rule_type, :would_have_blocked) do
        :package_unknown | 'license'   | 'allow' | 'enforced' | :allowed | nil         | nil
        :package_unknown | 'license'   | 'warn'  | 'enforced' | :warned  | 'license'   | nil
        :package_unknown | 'license'   | 'block' | 'enforced' | :denied  | 'license'   | nil
        :package_unknown | 'license'   | 'allow' | 'warn'     | :allowed | nil         | nil
        :package_unknown | 'license'   | 'warn'  | 'warn'     | :warned  | 'license'   | nil
        :package_unknown | 'license'   | 'block' | 'warn'     | :warned  | 'license'   | true
        :version_unknown | 'malicious' | 'allow' | 'enforced' | :allowed | nil         | nil
        :version_unknown | 'malicious' | 'warn'  | 'enforced' | :warned  | 'malicious' | nil
        :version_unknown | 'malicious' | 'block' | 'enforced' | :denied  | 'malicious' | nil
        :version_unknown | 'malicious' | 'allow' | 'warn'     | :allowed | nil         | nil
        :version_unknown | 'malicious' | 'warn'  | 'warn'     | :warned  | 'malicious' | nil
        :version_unknown | 'malicious' | 'block' | 'warn'     | :warned  | 'malicious' | true
        :license_unknown | 'license'   | 'allow' | 'enforced' | :allowed | nil         | nil
        :license_unknown | 'license'   | 'warn'  | 'enforced' | :warned  | 'license'   | nil
        :license_unknown | 'license'   | 'block' | 'enforced' | :denied  | 'license'   | nil
        :license_unknown | 'license'   | 'allow' | 'warn'     | :allowed | nil         | nil
        :license_unknown | 'license'   | 'warn'  | 'warn'     | :warned  | 'license'   | nil
        :license_unknown | 'license'   | 'block' | 'warn'     | :warned  | 'license'   | true
      end

      with_them do
        it 'applies the policy setting for the case', :aggregate_failures do
          expect(result.first.slice(:action, :reason, :would_have_blocked))
            .to eq({ action: action, reason: fallback_case, would_have_blocked: would_have_blocked }.compact)
          expect(result.first[:matched_rule]&.type).to eq(matched_rule_type)
        end
      end
    end

    context 'when an allowlisted license comes with an unknown one' do
      let(:license_coverage) do
        { package_found: true, version_found: true, version_parseable: true, license_known: false }
      end

      before do
        create_firewall_policy(name: 'fallback-policy', rules: [allowed_mit_rule],
          fallback_behavior: { license_unknown: 'block' })
      end

      it 'applies the license_unknown setting' do
        expect(result).to contain_exactly(include(action: :denied, reason: :license_unknown,
          matched_rule: have_attributes(type: 'license')))
      end
    end

    context 'when the version is unknown and the policy has only a license rule' do
      let(:license_coverage) do
        { package_found: true, version_found: false, version_parseable: true, license_known: true }
      end

      before do
        create_firewall_policy(name: 'fallback-policy', rules: [allowed_mit_rule],
          fallback_behavior: { version_unknown: 'block' })
      end

      it 'does not apply the version_unknown setting' do
        expect(result).to contain_exactly(include(action: :allowed, reason: :evaluation))
      end
    end

    context 'when known data denies and another rule of the policy falls back to block' do
      using RSpec::Parameterized::TableSyntax

      let(:license_coverage) do
        { package_found: true, version_found: false, version_parseable: true, license_known: true }
      end

      before do
        create_firewall_policy(name: 'fallback-policy', rules: [denied_malicious_rule, denied_mit_rule],
          enforcement_type: enforcement_type, fallback_behavior: { version_unknown: 'block' })
      end

      where(:enforcement_type, :action) do
        'enforced' | :denied
        'warn'     | :warned
      end

      with_them do
        it 'reports the denial from known data' do
          expect(result.first).to include(action: action, reason: :evaluation,
            matched_rule: have_attributes(type: 'license'),
            matched_rules: [have_attributes(type: 'license')]).and(exclude(:would_have_blocked))
        end
      end
    end

    context 'when several rules of the policy fall back to block' do
      let(:license_coverage) do
        { package_found: true, version_found: false, version_parseable: false, license_known: false }
      end

      before do
        create_firewall_policy(name: 'fallback-policy', rules: [allowed_mit_rule, denied_malicious_rule],
          fallback_behavior: { license_unknown: 'block', version_unknown: 'block' })
      end

      it 'joins their reasons in the details' do
        expect(result.first).to include(action: :denied, reason: :license_unknown,
          details: { reason: 'license unknown, version could not be parsed' })
      end
    end

    context 'when several rules of the policy fall back to block on the same case' do
      let(:license_coverage) do
        { package_found: false, version_found: false, version_parseable: false, license_known: false }
      end

      before do
        create_firewall_policy(name: 'fallback-policy', rules: [allowed_mit_rule, denied_malicious_rule],
          fallback_behavior: { package_unknown: 'block' })
      end

      it 'gives the reason once in the details' do
        expect(result.first).to include(action: :denied, reason: :package_unknown,
          details: { reason: 'package unknown' })
      end
    end

    context 'when a rule that falls back to block adds its own details' do
      let(:license_coverage) do
        { package_found: true, version_found: true, version_parseable: true, license_known: false }
      end

      before do
        allow_next_instance_of(::Security::DependencyFirewallPolicies::MaliciousRule) do |rule|
          allow(rule).to receive(:apply).and_return(
            action: :denied, reason: :license_unknown, details: { reason: 'release date unknown', age: { days: 10 } })
        end

        create_firewall_policy(name: 'fallback-policy', rules: [denied_malicious_rule, allowed_mit_rule],
          fallback_behavior: { license_unknown: 'block' })
      end

      it 'keeps those details and joins the reasons' do
        expect(result.first).to include(action: :denied, reason: :license_unknown,
          details: { reason: 'release date unknown, license unknown', age: { days: 10 } })
      end
    end

    context 'when a fallback warns ahead of a rule that warns on known data' do
      let(:license_coverage) do
        { package_found: true, version_found: true, version_parseable: true, license_known: false }
      end

      before do
        allow_next_instance_of(::Security::DependencyFirewallPolicies::MaliciousRule) do |rule|
          allow(rule).to receive(:apply).and_return(action: :warned, reason: :evaluation)
        end

        create_firewall_policy(name: 'fallback-policy', rules: [allowed_mit_rule, denied_malicious_rule],
          fallback_behavior: { license_unknown: 'warn' })
      end

      it 'reports the warning from known data' do
        expect(result.first).to include(action: :warned, reason: :evaluation,
          matched_rule: have_attributes(type: 'malicious'))
      end
    end

    context 'when fallback_behavior blocks every case but the policy does not use it' do
      let(:license_coverage) do
        { package_found: false, version_found: false, version_parseable: false, license_known: false }
      end

      let(:fallback_behavior) { { package_unknown: 'block', version_unknown: 'block', license_unknown: 'block' } }

      def create_policy(rules: [denied_mit_rule], **attributes)
        create_firewall_policy(name: 'fallback-policy', rules: rules, fallback_behavior: fallback_behavior,
          **attributes)
      end

      it 'keeps a user bypass' do
        create_policy(bypass_settings: { users: [{ id: user.id }], access_tokens: [] })

        expect(result).to contain_exactly(include(action: :allowed, reason: :user_bypassed))
      end

      it 'keeps an access token bypass' do
        token = create(:personal_access_token, user: user)
        create_policy(bypass_settings: { users: [], access_tokens: [{ id: token.id }] })

        expect(result).to contain_exactly(include(action: :allowed, reason: :token_bypassed))
      end

      it 'keeps a purl exception' do
        create_policy(rules: [denied_mit_rule.merge(exceptions: [{ purl: 'pkg:npm/lodash@4.17.21' }])])

        expect(result).to contain_exactly(include(action: :allowed, reason: :exception))
      end

      it 'keeps a policy without live rules unevaluated' do
        create_policy.dependency_firewall_policy_rules.update_all(rule_index: -1)

        expect(result).to contain_exactly(include(action: :allowed, reason: :no_rules))
      end

      it 'does not apply to package_version rules' do
        create_policy(rules: [{ type: 'package_version', denied: [{ name: 'lodash', version: '1.0.0' }] }])

        expect(result).to contain_exactly(include(action: :allowed, reason: :evaluation))
      end
    end

    # The boundary `policy.rules.none?` actually has to get right. The soft-deleted rule is the
    # denying one, so a scope that wrongly kept it would report denied instead of allowed.
    context 'when a linked policy mixes live and soft-deleted rules' do
      before do
        policy = create_firewall_policy(name: 'fw-policy', rules: [denied_mit_rule, denied_malicious_rule])
        policy.dependency_firewall_policy_rules.where(rule_index: 0).update_all(rule_index: -1)
      end

      it 'evaluates only the live rule' do
        expect(result).to match_array([
          { action: :allowed, reason: :evaluation, policy_name: 'fw-policy', security_policy: an_instance_of(Security::Policy) }
        ])
      end
    end

    context 'when config contains non-firewall policies' do
      before do
        # Use save without validation to create a record of a different type without meeting that
        # type's content schema - testing that the evaluator's type filter works correctly.
        build(:security_policy,
          security_orchestration_policy_configuration: policy_config,
          type: Security::Policy.types[:scan_execution_policy],
          content: {},
          policy_index: 0
        ).tap do |p|
          p.save!(validate: false)
          create(:security_policy_project_link, project: project, security_policy: p)
        end

        create_firewall_policy(name: 'fw-policy', rules: [denied_mit_rule], policy_index: 1)
      end

      it 'evaluates only firewall policies' do
        is_expected.to contain_exactly(include(action: :denied, policy_name: 'fw-policy'))
      end
    end

    context 'when license matches a denied rule' do
      before do
        create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule])
      end

      it 'returns denied result' do
        is_expected.to contain_exactly(include(action: :denied, reason: :evaluation, policy_name: 'test-policy'))
      end
    end

    context 'when license matches an allowed rule' do
      before do
        create_firewall_policy(name: 'test-policy', rules: [allowed_mit_rule])
      end

      it 'returns allowed result' do
        is_expected.to contain_exactly(include(action: :allowed, reason: :evaluation, policy_name: 'test-policy'))
      end
    end

    context 'when license does not match the denial rule' do
      let(:licenses) { ['GPL-3.0'] }

      before do
        create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule])
      end

      it 'returns allowed result' do
        is_expected.to contain_exactly(include(action: :allowed, reason: :evaluation, policy_name: 'test-policy'))
      end
    end

    context 'when purl is in the rule exceptions list' do
      before do
        create_firewall_policy(name: 'test-policy',
          rules: [
            {
              type: 'license',
              denied: [{ name: 'MIT' }],
              exceptions: [{ purl: 'pkg:npm/lodash@4.17.21' }]
            }
          ])
      end

      it 'returns exception result for the excepted purl' do
        is_expected.to contain_exactly(include(action: :allowed, reason: :exception, policy_name: 'test-policy'))
      end
    end

    context 'when user is in the policy bypass list' do
      let!(:policy) do
        create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule],
          bypass_settings: { users: [{ id: user.id }], access_tokens: [] })
      end

      it 'returns user bypassed result with the bypassed policy record' do
        is_expected.to contain_exactly(
          include(action: :allowed, reason: :user_bypassed, policy_name: 'test-policy', security_policy: policy)
        )
      end
    end

    context 'when user has a bypassing access token' do
      let!(:policy) do
        create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule],
          bypass_settings: {
            users: [],
            access_tokens: [{ id: create(:personal_access_token, user: user).id }]
          })
      end

      it 'returns token bypassed result with the bypassed policy record' do
        is_expected.to contain_exactly(
          include(action: :allowed, reason: :token_bypassed, policy_name: 'test-policy', security_policy: policy)
        )
      end
    end

    context 'with multiple policies' do
      before do
        create_firewall_policy(name: 'allow-policy', rules: [allowed_mit_rule], policy_index: 0)
        create_firewall_policy(name: 'deny-policy', rules: [denied_mit_rule], policy_index: 1)
      end

      it 'returns results from all policies' do
        is_expected.to contain_exactly(
          include(action: :allowed, reason: :evaluation, policy_name: 'allow-policy'),
          include(action: :denied, reason: :evaluation, policy_name: 'deny-policy')
        )
      end
    end

    # The real aggregation behind the mixed no_rules/evaluation result the enforcement service
    # unit-tests with a stubbed evaluator.
    context 'with one policy that has no live rule and one that evaluates' do
      before do
        empty = create_firewall_policy(name: 'empty-policy', rules: [denied_mit_rule], policy_index: 0)
        empty.dependency_firewall_policy_rules.update_all(rule_index: -1)
        create_firewall_policy(name: 'deny-policy', rules: [denied_mit_rule], policy_index: 1)
      end

      it 'reports each policy separately' do
        is_expected.to contain_exactly(
          include(action: :allowed, reason: :no_rules, policy_name: 'empty-policy'),
          include(action: :denied, reason: :evaluation, policy_name: 'deny-policy')
        )
      end
    end

    context 'with multiple rules where one denies and one allows' do
      let(:malicious_packages) { [{ advisory: { id: 'MAL-0001' } }] }

      before do
        create_firewall_policy(name: 'mixed-policy', rules: [allowed_mit_rule, denied_malicious_rule])
      end

      it 'returns denied result because any denying rule takes precedence' do
        is_expected.to contain_exactly(include(action: :denied, reason: :evaluation, policy_name: 'mixed-policy'))
      end
    end

    context 'with multiple rules that all deny' do
      let(:malicious_packages) { [{ advisory: { id: 'MAL-0001' } }] }

      before do
        create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule, denied_malicious_rule])
      end

      it 'returns denied result' do
        is_expected.to contain_exactly(include(action: :denied, reason: :evaluation, policy_name: 'test-policy'))
      end
    end

    context 'when enforcement_type is enforced' do
      before do
        create_firewall_policy(name: 'enforced-policy', rules: [denied_mit_rule], enforcement_type: 'enforced')
      end

      it 'returns denied result when rule denies' do
        is_expected.to contain_exactly(include(action: :denied, reason: :evaluation, policy_name: 'enforced-policy'))
      end
    end

    context 'when enforcement_type is warn' do
      context 'when rule denies' do
        before do
          create_firewall_policy(name: 'warn-policy', rules: [denied_mit_rule], enforcement_type: 'warn')
        end

        it 'returns warned result' do
          is_expected.to contain_exactly(include(action: :warned, reason: :evaluation, policy_name: 'warn-policy'))
        end
      end

      context 'when rule allows' do
        before do
          create_firewall_policy(name: 'warn-policy', rules: [allowed_mit_rule], enforcement_type: 'warn')
        end

        it 'returns allowed result' do
          is_expected.to contain_exactly(include(action: :allowed, reason: :evaluation, policy_name: 'warn-policy'))
        end
      end
    end

    context 'when a rule asks for a warning' do
      let(:warning) { { action: :warned, reason: :evaluation, details: { reason: 'release date unknown' } } }

      before do
        allow_next_instance_of(::Security::DependencyFirewallPolicies::MaliciousRule) do |rule|
          allow(rule).to receive(:apply).and_return(warning)
        end
      end

      context 'when the policy is enforced' do
        before do
          create_firewall_policy(name: 'enforced-policy', rules: [denied_malicious_rule, allowed_mit_rule])
        end

        it 'warns with that rule' do
          is_expected.to contain_exactly(include(
            action: :warned,
            reason: :evaluation,
            matched_rule: have_attributes(type: 'malicious'),
            matched_rules: [have_attributes(type: 'malicious')],
            details: { reason: 'release date unknown' }
          ))
        end
      end

      context 'when another rule in the policy denies' do
        before do
          create_firewall_policy(name: 'enforced-policy', rules: [denied_malicious_rule, denied_mit_rule])
        end

        it 'denies with the denying rule only' do
          is_expected.to contain_exactly(include(action: :denied, matched_rules: [have_attributes(type: 'license')]))
        end
      end

      context 'when the policy is in warn mode' do
        before do
          create_firewall_policy(name: 'warn-policy', rules: [denied_malicious_rule], enforcement_type: 'warn')
        end

        it 'warns with that rule' do
          is_expected.to contain_exactly(include(action: :warned, matched_rules: [have_attributes(type: 'malicious')]))
        end
      end

      context 'when the package is excepted from the warning rule' do
        before do
          create_firewall_policy(name: 'enforced-policy',
            rules: [denied_malicious_rule.merge(exceptions: [{ purl: 'pkg:npm/lodash@4.17.21' }])])
        end

        it 'allows the package as an exception' do
          is_expected.to contain_exactly(include(action: :allowed, reason: :exception))
        end
      end
    end

    context 'with multiple policies having different enforcement types' do
      before do
        create_firewall_policy(name: 'enforced-policy', rules: [denied_mit_rule],
          enforcement_type: 'enforced', policy_index: 0)
        create_firewall_policy(name: 'warn-policy', rules: [denied_mit_rule],
          enforcement_type: 'warn', policy_index: 1)
      end

      it 'returns correct action for each policy' do
        is_expected.to contain_exactly(
          include(action: :denied, policy_name: 'enforced-policy'),
          include(action: :warned, policy_name: 'warn-policy')
        )
      end
    end

    context 'with a malicious rule' do
      # The denied/allowed distinction here depends solely on malicious_packages being forwarded
      # into the rule metadata, so these also cover that forwarding.
      context 'when the package is flagged as malicious' do
        let(:malicious_packages) { [{ advisory: { id: 'MAL-0001' } }] }

        before do
          create_firewall_policy(name: 'malicious-policy', rules: [denied_malicious_rule])
        end

        it 'returns denied result' do
          is_expected.to contain_exactly(include(action: :denied, reason: :evaluation, policy_name: 'malicious-policy'))
        end
      end

      context 'when the package is flagged as malicious under warn enforcement' do
        let(:malicious_packages) { [{ advisory: { id: 'MAL-0001' } }] }

        before do
          create_firewall_policy(name: 'malicious-warn-policy', rules: [denied_malicious_rule],
            enforcement_type: 'warn')
        end

        it 'returns warned result' do
          is_expected.to contain_exactly(
            include(action: :warned, reason: :evaluation, policy_name: 'malicious-warn-policy')
          )
        end
      end

      context 'when no malicious data flags the package' do
        let(:malicious_packages) { [] }

        before do
          create_firewall_policy(name: 'malicious-policy', rules: [denied_malicious_rule])
        end

        it 'returns allowed result' do
          is_expected.to contain_exactly(
            include(action: :allowed, reason: :evaluation, policy_name: 'malicious-policy')
          )
        end
      end
    end

    context 'with a package_version rule' do
      let(:version) { '4.17.20' }
      let(:denied_package_version_rule) do
        { type: 'package_version', denied: [{ name: 'lodash', version: '4.17.20' }] }
      end

      before do
        create_firewall_policy(name: 'package-version-policy', rules: [denied_package_version_rule])
      end

      context 'when dependency_firewall_access is enabled' do
        it 'denies the exact name and version' do
          is_expected.to contain_exactly(
            include(action: :denied, reason: :evaluation, policy_name: 'package-version-policy')
          )
        end

        context 'when the version differs' do
          let(:version) { '4.17.21' }

          it 'allows the package' do
            is_expected.to contain_exactly(
              include(action: :allowed, reason: :evaluation, policy_name: 'package-version-policy')
            )
          end
        end
      end

      context 'when dependency_firewall_access is disabled' do
        before do
          stub_feature_flags(dependency_firewall_access: false)
        end

        it 'does not evaluate the policy' do
          is_expected.to be_empty
        end
      end

      context 'when dependency_firewall_package_version is disabled' do
        before do
          stub_feature_flags(dependency_firewall_package_version: false)
        end

        it 'does not evaluate the rule' do
          is_expected.to contain_exactly(include(action: :allowed, policy_name: 'package-version-policy'))
        end
      end
    end

    context 'with the matched_rule detail' do
      context 'when a rule denies' do
        before do
          create_firewall_policy(name: 'deny-policy', rules: [denied_mit_rule])
        end

        it 'includes the deciding rule in the denied result' do
          is_expected.to contain_exactly(
            include(action: :denied, matched_rule: have_attributes(type: 'license', denied_names: ['MIT']))
          )
        end
      end

      context 'when a rule denies under warn enforcement' do
        before do
          create_firewall_policy(name: 'warn-policy', rules: [denied_mit_rule], enforcement_type: 'warn')
        end

        it 'includes the deciding rule in the warned result' do
          is_expected.to contain_exactly(
            include(action: :warned, matched_rule: have_attributes(type: 'license', denied_names: ['MIT']))
          )
        end
      end

      context 'when a rule allows' do
        before do
          create_firewall_policy(name: 'allow-policy', rules: [allowed_mit_rule])
        end

        it 'does not include a matched_rule' do
          expect(result.first).not_to have_key(:matched_rule)
        end
      end
    end

    context 'with a persisted risk_severity policy' do
      before do
        create_firewall_policy(
          name: 'deny-high-volume',
          rules: [{ type: 'risk_severity', denied: [{ severity: 'high', threshold: 1 }] }]
        )
      end

      # Own subject because the file-wide subject(:result) passes no vulnerabilities: argument.
      subject(:evaluation) do
        described_class.new(project, user).evaluate(name,
          purl_type: purl_type, version: version, licenses: [], malicious_packages: [],
          vulnerabilities: [{ id: 'CVE-1', severity: 'high' }, { id: 'CVE-2', severity: 'high' }])
      end

      it 'denies and carries the tally onto the policy result' do
        expect(evaluation).to contain_exactly(
          include(action: :denied, policy_name: 'deny-high-volume',
            details: { exceeded: [{ severity: 'high', count: 2, threshold: 1 }] })
        )
      end

      context 'when the policy warns instead of enforcing' do
        before do
          create_firewall_policy(
            name: 'warn-high-volume', enforcement_type: 'warn', policy_index: 1,
            rules: [{ type: 'risk_severity', denied: [{ severity: 'high', threshold: 1 }] }]
          )
        end

        it 'carries the tally on the warned result too' do
          expect(evaluation).to include(
            include(action: :warned, policy_name: 'warn-high-volume',
              details: { exceeded: [{ severity: 'high', count: 2, threshold: 1 }] })
          )
        end
      end
    end

    context 'with the matched_rules detail' do
      let(:malicious_packages) { [{ advisory: { id: 'MAL-0001' } }] }

      context 'when several rules of one policy deny' do
        before do
          create_firewall_policy(name: 'deny-policy', rules: [denied_mit_rule, denied_malicious_rule])
        end

        it 'carries every denying rule, while matched_rule stays the first', :aggregate_failures do
          denied = result.first

          expect(denied[:matched_rules]).to contain_exactly(
            have_attributes(type: 'license'), have_attributes(type: 'malicious')
          )
          expect(denied[:matched_rule]).to eq(denied[:matched_rules].first)
        end
      end

      context 'when several rules deny under warn enforcement' do
        before do
          create_firewall_policy(name: 'warn-policy', rules: [denied_mit_rule, denied_malicious_rule],
            enforcement_type: 'warn')
        end

        it 'carries every denying rule in the warned result' do
          expect(result.first).to include(
            action: :warned,
            matched_rules: contain_exactly(have_attributes(type: 'license'), have_attributes(type: 'malicious'))
          )
        end
      end

      context 'when only one of the rules denies' do
        before do
          create_firewall_policy(name: 'deny-policy', rules: [denied_malicious_rule, allowed_mit_rule])
        end

        it 'carries only the denying rule' do
          expect(result.first[:matched_rules]).to contain_exactly(have_attributes(type: 'malicious'))
        end
      end
    end

    context 'when a package_version deny entry and a rule listed before it both deny' do
      using RSpec::Parameterized::TableSyntax

      let(:denied_lodash_entry_rule) do
        { type: 'package_version', denied: [{ name: 'lodash', version: '4.17.21' }] }
      end

      where(:enforcement_type, :action) do
        'enforced' | :denied
        'warn'     | :warned
      end

      with_them do
        before do
          create_firewall_policy(name: 'mixed-policy', rules: [denied_mit_rule, denied_lodash_entry_rule],
            enforcement_type: enforcement_type)
        end

        it 'reports the deny entry as the matched rule', :aggregate_failures do
          policy_result = result.first

          expect(policy_result).to include(action: action, matched_rule: have_attributes(type: 'package_version'))
          expect(policy_result[:matched_rules]).to match(
            [have_attributes(type: 'package_version'), have_attributes(type: 'license')]
          )
        end
      end
    end

    it 'does not produce an N+1 when iterating policies' do
      evaluator = described_class.new(project, user)

      create_list(:security_policy, 3, :dependency_firewall_policy)

      control = ActiveRecord::QueryRecorder.new { evaluator.send(:policies).each(&:rules) }

      create_list(:security_policy, 3, :dependency_firewall_policy)

      expect { evaluator.send(:policies).each(&:rules) }.not_to exceed_query_limit(control)
    end

    context 'with a release date' do
      let(:release_date) do
        ::Security::DependencyFirewall::FetchPackageReleaseDateService::Result.new(
          status: :found, published_at: 10.days.ago)
      end

      before do
        create_firewall_policy(name: 'license-policy', rules: [denied_mit_rule])
      end

      it 'passes it to each rule' do
        expect_next_instance_of(::Security::DependencyFirewallPolicies::LicenseRule) do |rule|
          expect(rule).to receive(:evaluate)
            .with(anything, metadata: hash_including(release_date: release_date)).and_call_original
        end

        described_class.new(project, user).evaluate(name,
          purl_type: purl_type, version: version, licenses: licenses, release_date: release_date)
      end
    end

    context 'without a release date' do
      before do
        create_firewall_policy(name: 'license-policy', rules: [denied_mit_rule])
      end

      it 'passes nil to each rule' do
        expect_next_instance_of(::Security::DependencyFirewallPolicies::LicenseRule) do |rule|
          expect(rule).to receive(:evaluate)
            .with(anything, metadata: hash_including(release_date: nil)).and_call_original
        end

        result
      end
    end

    context 'with an age rule' do
      using RSpec::Parameterized::TableSyntax

      let(:age_unknown) { nil }
      let(:age_rule) { { type: 'age', denied: [{ newer_than: 3 }] } }
      let(:fallback_behavior) { { age_unknown: age_unknown } if age_unknown }
      let(:release_date) do
        ::Security::DependencyFirewall::FetchPackageReleaseDateService::Result.new(
          status: status, published_at: published_ago&.ago)
      end

      subject(:result) do
        described_class.new(project, user).evaluate(name, purl_type: purl_type, version: version,
          licenses: licenses, license_coverage: license_coverage, release_date: release_date)
      end

      where(:enforcement_type, :status, :published_ago, :age_unknown, :action, :reason) do
        'enforced' | :found        | 1.day   | nil     | :denied  | :evaluation
        'warn'     | :found        | 1.day   | nil     | :warned  | :evaluation
        'enforced' | :found        | 10.days | 'block' | :allowed | :evaluation
        'enforced' | :unknown      | nil     | nil     | :allowed | :age_unknown
        'enforced' | :unknown      | nil     | 'warn'  | :warned  | :age_unknown
        'enforced' | :unknown      | nil     | 'block' | :denied  | :age_unknown
        'enforced' | :sync_pending | nil     | 'block' | :denied  | :age_unknown
        'warn'     | :unknown      | nil     | 'warn'  | :warned  | :age_unknown
        'warn'     | :unknown      | nil     | 'block' | :warned  | :age_unknown
      end

      with_them do
        before do
          create_firewall_policy(name: 'age-policy', rules: [age_rule], enforcement_type: enforcement_type,
            fallback_behavior: fallback_behavior)
        end

        it { is_expected.to contain_exactly(include(action: action, reason: reason, policy_name: 'age-policy')) }
      end

      context 'when age_unknown blocks in a warn-only policy' do
        let(:status) { :unknown }
        let(:published_ago) { nil }

        before do
          create_firewall_policy(name: 'age-policy', rules: [age_rule], enforcement_type: 'warn',
            fallback_behavior: { age_unknown: 'block' })
        end

        it 'says it would have blocked' do
          is_expected.to contain_exactly(include(action: :warned, reason: :age_unknown, would_have_blocked: true))
        end
      end

      context 'when only one of two policies sets age_unknown' do
        let(:status) { :unknown }
        let(:published_ago) { nil }

        before do
          create_firewall_policy(name: 'blocking-policy', rules: [age_rule], policy_index: 0,
            fallback_behavior: { age_unknown: 'block' })
          create_firewall_policy(name: 'default-policy', rules: [age_rule], policy_index: 1)
        end

        it 'follows the setting of each policy' do
          is_expected.to contain_exactly(
            include(action: :denied, policy_name: 'blocking-policy'),
            include(action: :allowed, policy_name: 'default-policy')
          )
        end
      end

      context 'when the policy sets only age_unknown to block' do
        let(:status) { :unknown }
        let(:published_ago) { nil }
        let(:license_coverage) do
          { package_found: package_found, version_found: package_found, version_parseable: true,
            license_known: package_found }
        end

        before do
          create_firewall_policy(name: 'age-policy', rules: [age_rule], fallback_behavior: { age_unknown: 'block' })
        end

        where(:package_found, :action, :reason) do
          false | :allowed | :package_unknown
          true  | :denied  | :age_unknown
        end

        with_them do
          it { is_expected.to contain_exactly(include(action: action, reason: reason)) }

          context 'when dependency_firewall_fallback_behavior is disabled' do
            before do
              stub_feature_flags(dependency_firewall_fallback_behavior: false)
            end

            it { is_expected.to contain_exactly(include(action: :allowed, reason: :evaluation)) }
          end
        end
      end

      context 'when age_unknown blocks and another rule denies on known data' do
        let(:status) { :unknown }
        let(:published_ago) { nil }

        before do
          create_firewall_policy(name: 'age-policy', rules: [age_rule, denied_mit_rule],
            fallback_behavior: { age_unknown: 'block' })
        end

        it 'reports only the rule that denied on known data' do
          is_expected.to contain_exactly(include(
            action: :denied,
            reason: :evaluation,
            matched_rule: have_attributes(type: 'license'),
            matched_rules: [have_attributes(type: 'license')]
          ).and(exclude(:details)))
        end
      end

      context 'when age_unknown warns in an enforced policy' do
        let(:status) { :unknown }
        let(:published_ago) { nil }
        let(:age_unknown) { 'warn' }

        context 'when no other rule denies' do
          before do
            create_firewall_policy(name: 'age-policy', rules: [age_rule], fallback_behavior: fallback_behavior)
          end

          it 'reports the age rule and why it warned' do
            is_expected.to contain_exactly(include(
              action: :warned,
              reason: :age_unknown,
              matched_rule: have_attributes(type: 'age'),
              matched_rules: [have_attributes(type: 'age')],
              details: {
                reason: 'release date unknown (minimum age 3 days)',
                age: { min_age_days: 3, release_date_status: 'unknown' }
              }
            ))
          end
        end

        context 'when another rule in the policy denies' do
          before do
            create_firewall_policy(name: 'age-policy', rules: [age_rule, denied_mit_rule],
              fallback_behavior: fallback_behavior)
          end

          it 'denies with the denying rule' do
            is_expected.to contain_exactly(include(
              action: :denied,
              matched_rule: have_attributes(type: 'license'),
              matched_rules: [have_attributes(type: 'license')]
            ))
          end
        end
      end
    end
  end

  describe 'package_version rules' do
    let(:evaluator) { described_class.new(project, user) }
    let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }
    let(:license_rule) do
      ::Security::DependencyFirewallPolicies::Rule.by_type({ type: 'license', denied: [{ name: 'MIT' }] })
    end

    let(:package_version_rule) do
      ::Security::DependencyFirewallPolicies::Rule.by_type(
        { type: 'package_version', denied: [{ name: 'lodash', version: '4.17.21' }] }
      )
    end

    let(:policy) do
      instance_double(::Security::DependencyFirewallPolicies::DependencyFirewallPolicy,
        rules: [license_rule, package_version_rule])
    end

    subject(:matching_rules) { evaluator.send(:matching_rules, policy, package, { licenses: ['MIT'] }) }

    context 'when both flags are enabled for the top-level group' do
      before do
        stub_feature_flags(
          dependency_firewall_access: project.root_ancestor,
          dependency_firewall_package_version: project.root_ancestor
        )
      end

      it 'evaluates every rule' do
        is_expected.to contain_exactly(
          include(action: :denied, rule: license_rule),
          include(action: :denied, rule: package_version_rule)
        )
      end
    end

    context 'when dependency_firewall_access is disabled' do
      before do
        stub_feature_flags(dependency_firewall_access: false)
      end

      it 'skips only the package_version rule' do
        is_expected.to contain_exactly(include(action: :denied, rule: license_rule))
      end
    end

    context 'when dependency_firewall_access is enabled for an unrelated group' do
      before do
        stub_feature_flags(dependency_firewall_access: create(:group))
      end

      it 'skips only the package_version rule' do
        is_expected.to contain_exactly(include(action: :denied, rule: license_rule))
      end
    end

    context 'when only the access flag is enabled for the top-level group' do
      before do
        stub_feature_flags(
          dependency_firewall_access: project.root_ancestor,
          dependency_firewall_package_version: false
        )
      end

      it 'skips only the package_version rule' do
        is_expected.to contain_exactly(include(action: :denied, rule: license_rule))
      end
    end

    context 'when the package_version flag is enabled for an unrelated group' do
      before do
        stub_feature_flags(
          dependency_firewall_access: project.root_ancestor,
          dependency_firewall_package_version: create(:group)
        )
      end

      it 'skips only the package_version rule' do
        is_expected.to contain_exactly(include(action: :denied, rule: license_rule))
      end
    end
  end

  describe 'age rules' do
    let(:evaluator) { described_class.new(project, user) }
    let(:package) { { name: 'lodash', purl_type: 'npm', version: '4.17.21' } }
    let(:license_rule) do
      ::Security::DependencyFirewallPolicies::Rule.by_type({ type: 'license', denied: [{ name: 'MIT' }] })
    end

    let(:age_rule) do
      ::Security::DependencyFirewallPolicies::Rule.by_type({ type: 'age', denied: [{ newer_than: 3 }] })
    end

    # A double, because these examples only need the rules of one policy.
    let(:policy) do
      instance_double(::Security::DependencyFirewallPolicies::DependencyFirewallPolicy,
        rules: [license_rule, age_rule])
    end

    subject(:matching_rules) do
      evaluator.send(:matching_rules, policy, package, { licenses: ['MIT'], fallbacks: { age_unknown: 'warn' } })
    end

    shared_examples 'skips only the age rule' do
      it 'does not evaluate the age rule', :aggregate_failures do
        expect(age_rule).not_to receive(:evaluate)

        is_expected.to contain_exactly(include(action: :denied, rule: license_rule))
      end
    end

    context 'when both flags are enabled for the top-level group' do
      before do
        stub_feature_flags(
          dependency_firewall_access: project.root_ancestor,
          dependency_firewall_age_rule: project.root_ancestor
        )
      end

      it 'evaluates every rule, and the age rule warns because no release date is passed', :aggregate_failures do
        expect(age_rule).to receive(:evaluate).and_call_original

        is_expected.to contain_exactly(
          include(action: :denied, rule: license_rule),
          include(action: :warned, rule: age_rule)
        )
      end
    end

    context 'when dependency_firewall_access is disabled' do
      before do
        stub_feature_flags(dependency_firewall_access: false)
      end

      it_behaves_like 'skips only the age rule'
    end

    context 'when dependency_firewall_access is enabled for an unrelated group' do
      before do
        stub_feature_flags(dependency_firewall_access: create(:group))
      end

      it_behaves_like 'skips only the age rule'
    end

    context 'when only the access flag is enabled for the top-level group' do
      before do
        stub_feature_flags(
          dependency_firewall_access: project.root_ancestor,
          dependency_firewall_age_rule: false
        )
      end

      it_behaves_like 'skips only the age rule'
    end

    context 'when the age rule flag is enabled for an unrelated group' do
      before do
        stub_feature_flags(
          dependency_firewall_access: project.root_ancestor,
          dependency_firewall_age_rule: create(:group)
        )
      end

      it_behaves_like 'skips only the age rule'
    end
  end

  describe '#release_date_required?' do
    let(:evaluator) { described_class.new(project, user) }

    subject(:release_date_required) { evaluator.release_date_required? }

    def evaluate_package(evaluator)
      evaluator.evaluate(name, purl_type: purl_type, version: version, licenses: licenses)
    end

    context 'when no policy is linked' do
      it { is_expected.to be(false) }
    end

    it 'reads the rules of every policy in one query' do
      create_firewall_policy(name: 'policy-0', rules: [denied_mit_rule], policy_index: 0)
      control = ActiveRecord::QueryRecorder.new { described_class.new(project, user).release_date_required? }

      create_firewall_policy(name: 'policy-1', rules: [denied_mit_rule], policy_index: 1)

      expect { described_class.new(project, user).release_date_required? }.not_to exceed_query_limit(control)
    end

    context 'when the linked policy has only license rules' do
      before do
        create_firewall_policy(name: 'license-policy', rules: [denied_mit_rule])
      end

      it { is_expected.to be(false) }
    end

    context 'when the linked policy has an age rule' do
      let(:age_rule) { { type: 'age', denied: [{ newer_than: 3 }] } }

      before do
        create_firewall_policy(name: 'age-policy', rules: [denied_mit_rule, age_rule])
      end

      it { is_expected.to be(true) }

      it 'adds no queries to the evaluation that follows', :aggregate_failures do
        evaluate_package(described_class.new(project, user))
        control = ActiveRecord::QueryRecorder.new { evaluate_package(described_class.new(project, user)) }

        required = nil
        expect do
          required = evaluator.release_date_required?
          evaluate_package(evaluator)
        end.not_to exceed_query_limit(control)
        expect(required).to be(true)
      end

      context 'when the age rule flag is disabled' do
        before do
          stub_feature_flags(dependency_firewall_age_rule: false)
        end

        it { is_expected.to be(false) }
      end

      context 'when dependency_firewall_access is disabled' do
        before do
          stub_feature_flags(dependency_firewall_access: false)
        end

        it { is_expected.to be(false) }
      end
    end
  end

  describe '#bypassed?' do
    subject(:evaluator) { described_class.new(project, user) }

    it 'is false without policies' do
      expect(evaluator.bypassed?).to be(false)
    end

    it 'is false when no policy bypasses the user' do
      create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule])

      expect(evaluator.bypassed?).to be(false)
    end

    it 'is true when one of several policies lists the user' do
      create_firewall_policy(name: 'plain-policy', rules: [denied_mit_rule], policy_index: 0)
      create_firewall_policy(name: 'bypass-policy', rules: [denied_mit_rule], policy_index: 1,
        bypass_settings: { users: [{ id: user.id }], access_tokens: [] })

      expect(evaluator.bypassed?).to be(true)
    end

    it 'is true when the user has a bypassing access token' do
      create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule],
        bypass_settings: { users: [], access_tokens: [{ id: create(:personal_access_token, user: user).id }] })

      expect(evaluator.bypassed?).to be(true)
    end

    it 'is false when the listed access token is revoked' do
      token = create(:personal_access_token, :revoked, user: user)
      create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule],
        bypass_settings: { users: [], access_tokens: [{ id: token.id }] })

      expect(evaluator.bypassed?).to be(false)
    end

    it 'checks the access tokens once when the policies are evaluated afterwards' do
      create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule],
        bypass_settings: { users: [], access_tokens: [{ id: create(:personal_access_token).id }] })
      evaluator.bypassed?

      recorder = ActiveRecord::QueryRecorder.new do
        evaluator.evaluate(name, purl_type: purl_type, version: version, licenses: licenses)
      end

      expect(recorder.log).to all(exclude('personal_access_tokens'))
    end

    it 'does not load the rules' do
      create_firewall_policy(name: 'test-policy', rules: [denied_mit_rule])

      recorder = ActiveRecord::QueryRecorder.new { evaluator.bypassed? }

      expect(recorder.log).to all(exclude('dependency_firewall_policy_rules'))
    end
  end

  describe '#policy_checksums' do
    subject(:evaluator) { described_class.new(project, user) }

    it 'is empty without policies' do
      expect(evaluator.policy_checksums).to eq([])
    end

    it 'returns the sorted checksums of the enabled policies' do
      policies = [0, 1].map do |index|
        create_firewall_policy(name: "policy-#{index}", rules: [denied_mit_rule], policy_index: index)
      end
      create(:security_policy, :dependency_firewall_policy, enabled: false,
        security_orchestration_policy_configuration: policy_config, policy_index: 2, linked_projects: [project])

      expect(evaluator.policy_checksums).to eq(policies.map(&:checksum).sort)
    end
  end

  describe 'rule loading' do
    def evaluate
      described_class.new(project, user).evaluate(name, purl_type: purl_type, licenses: licenses)
    end

    it 'loads the rules of every policy in one query' do
      create_firewall_policy(name: 'policy-0', rules: [denied_mit_rule], policy_index: 0)
      control = ActiveRecord::QueryRecorder.new { evaluate }

      create_firewall_policy(name: 'policy-1', rules: [denied_mit_rule], policy_index: 1)

      expect { evaluate }.not_to exceed_query_limit(control)
    end
  end

  describe 'allowed package_version entries' do
    let_it_be(:root_group) { create(:group) }
    let_it_be(:subgroup) { create(:group, parent: root_group) }
    let_it_be(:group_project) { create(:project, group: subgroup) }
    let_it_be(:root_config) do
      create(:security_orchestration_policy_configuration, :namespace, namespace: root_group)
    end

    let_it_be(:subgroup_config) do
      create(:security_orchestration_policy_configuration, :namespace, namespace: subgroup)
    end

    let_it_be(:project_config) { create(:security_orchestration_policy_configuration, project: group_project) }

    let(:project) { group_project }
    let(:allowed_lodash_rule) do
      { type: 'package_version', allowed: [{ name: 'lodash', version: '4.17.21', reason: 'Approved' }] }
    end

    def create_policy_at(config, name, rules, enforcement_type: 'enforced')
      create_firewall_policy(name: name, rules: rules, config: config, enforcement_type: enforcement_type,
        policy_index: config.security_policies.count)
    end

    def result_for(policy_name)
      result.find { |policy_result| policy_result[:policy_name] == policy_name }
    end

    def allow_listed_by(policy_name)
      include(action: :allowed, reason: :allow_listed, details: include(allowed_by: include(policy_name: policy_name)))
    end

    context 'when the allowed entry is in the policy whose rule it lifts' do
      before do
        create_policy_at(project_config, 'project-policy', [denied_mit_rule, allowed_lodash_rule])
      end

      it 'allows the package and names the entry and the rule it lifted', :aggregate_failures do
        expect(result).to contain_exactly(
          include(action: :allowed, reason: :allow_listed, policy_name: 'project-policy',
            details: {
              allowed_by: { policy_name: 'project-policy', name: 'lodash', version: '4.17.21', reason: 'Approved' },
              lifted: { action: :denied, reason: :evaluation, matched_rules: [have_attributes(type: 'license')] }
            })
        )
        expect(result.first).not_to have_key(:matched_rule)
      end
    end

    context 'when the allowed entry lifts a license rule and a malicious rule in its policy' do
      let(:malicious_packages) { [{ advisory: { id: 'MAL-0001' } }] }

      before do
        create_policy_at(project_config, 'project-policy',
          [denied_mit_rule, denied_malicious_rule, allowed_lodash_rule])
      end

      it 'names every rule it lifted' do
        expect(result_for('project-policy')).to include(reason: :allow_listed,
          details: include(lifted: {
            action: :denied,
            reason: :evaluation,
            matched_rules: contain_exactly(have_attributes(type: 'license'), have_attributes(type: 'malicious'))
          }))
      end
    end

    context 'when the allowed entry is for a package PMDB does not know and package_unknown blocks' do
      let(:licenses) { [] }
      let(:license_coverage) do
        { package_found: false, version_found: false, version_parseable: false, license_known: false }
      end

      before do
        create_firewall_policy(name: 'project-policy', config: project_config,
          rules: [denied_mit_rule, denied_malicious_rule, allowed_lodash_rule],
          fallback_behavior: { package_unknown: 'block' })
      end

      it 'allows the package and names the fallback it lifted' do
        expect(result).to contain_exactly(
          include(action: :allowed, reason: :allow_listed, policy_name: 'project-policy',
            details: include(lifted: {
              action: :denied,
              reason: :package_unknown,
              matched_rules: contain_exactly(have_attributes(type: 'license'), have_attributes(type: 'malicious'))
            }))
        )
      end
    end

    context 'when the allowed entry lifts a warning in a sibling warn policy' do
      before do
        create_policy_at(project_config, 'project-allow', [allowed_lodash_rule])
        create_firewall_policy(name: 'project-warn', rules: [denied_mit_rule], config: project_config,
          enforcement_type: 'warn', policy_index: project_config.security_policies.count)
      end

      it 'names the warning it lifted on the warn policy', :aggregate_failures do
        expect(result_for('project-warn')).to include(action: :allowed, reason: :allow_listed,
          details: include(lifted: {
            action: :warned, reason: :evaluation, matched_rules: [have_attributes(type: 'license')]
          }))
        expect(result_for('project-allow')[:details]).not_to have_key(:lifted)
      end
    end

    context 'when two policies at the same level allow the version' do
      let!(:first_allow) { create_policy_at(project_config, 'first-allow', [allowed_lodash_rule]) }
      let!(:second_allow) { create_policy_at(project_config, 'second-allow', [allowed_lodash_rule]) }
      let!(:project_block) { create_policy_at(project_config, 'project-block', [denied_mit_rule]) }

      def block_result_with_policies_loaded_as(loaded_policies)
        evaluator = described_class.new(project, user)
        allow(evaluator).to receive(:policies).and_return(loaded_policies)

        evaluator.evaluate(name, purl_type: purl_type, version: version, licenses: licenses)
          .find { |policy_result| policy_result[:policy_name] == 'project-block' }
      end

      it 'lifts the block with the lower-ID allow whatever order the policies load in', :aggregate_failures do
        expect(block_result_with_policies_loaded_as([first_allow, second_allow, project_block]))
          .to allow_listed_by('first-allow')
        expect(block_result_with_policies_loaded_as([second_allow, first_allow, project_block]))
          .to allow_listed_by('first-allow')
      end
    end

    context 'when a warn-mode policy allows the version' do
      context 'with an enforced policy at the same level that blocks it' do
        before do
          create_policy_at(project_config, 'warn-allow', [allowed_lodash_rule], enforcement_type: 'warn')
          create_policy_at(project_config, 'enforced-block', [denied_mit_rule])
        end

        it 'keeps the block' do
          expect(result_for('enforced-block'))
            .to include(action: :denied, matched_rule: have_attributes(type: 'license'))
        end
      end

      context 'with a warn-mode policy at the same level that warns about it' do
        before do
          create_policy_at(project_config, 'warn-allow', [allowed_lodash_rule], enforcement_type: 'warn')
          create_policy_at(project_config, 'warn-block', [denied_mit_rule], enforcement_type: 'warn')
        end

        it 'lifts the warning' do
          expect(result_for('warn-block')).to allow_listed_by('warn-allow')
        end
      end

      context 'with a license rule in the same policy that warns about it' do
        before do
          create_policy_at(project_config, 'warn-allow', [denied_mit_rule, allowed_lodash_rule],
            enforcement_type: 'warn')
        end

        it 'lifts its own warning' do
          expect(result_for('warn-allow')).to allow_listed_by('warn-allow')
        end
      end

      context 'when it is a group policy' do
        before do
          create_policy_at(root_config, 'root-warn-allow', [allowed_lodash_rule], enforcement_type: 'warn')
          create_policy_at(subgroup_config, 'subgroup-warn-block', [denied_mit_rule], enforcement_type: 'warn')
          create_policy_at(project_config, 'project-block', [denied_mit_rule])
        end

        it 'lifts warn-mode policies below it but not an enforced project policy', :aggregate_failures do
          expect(result_for('subgroup-warn-block')).to allow_listed_by('root-warn-allow')
          expect(result_for('project-block'))
            .to include(action: :denied, matched_rule: have_attributes(type: 'license'))
        end

        context 'when an enforced project policy also allows the version' do
          before do
            create_policy_at(project_config, 'project-allow', [allowed_lodash_rule])
          end

          it 'lifts the enforced project policy with the enforced allow' do
            expect(result_for('project-block')).to allow_listed_by('project-allow')
          end
        end
      end
    end

    context 'when an enforced group policy allows the version and a warn-mode project policy warns about it' do
      before do
        create_policy_at(root_config, 'root-allow', [allowed_lodash_rule])
        create_policy_at(project_config, 'project-warn-block', [denied_mit_rule], enforcement_type: 'warn')
      end

      it 'lifts the warning' do
        expect(result_for('project-warn-block')).to allow_listed_by('root-allow')
      end
    end

    context 'when a denied entry in the same policy also matches' do
      using RSpec::Parameterized::TableSyntax

      where(:enforcement_type, :action) do
        'enforced' | :denied
        'warn'     | :warned
      end

      with_them do
        before do
          create_firewall_policy(name: 'project-policy', config: project_config, enforcement_type: enforcement_type,
            rules: [{
              type: 'package_version',
              denied: [{ name: 'lodash', version: '>=4.0.0' }],
              allowed: [{ name: 'lodash', version: '4.17.21' }]
            }])
        end

        it 'keeps the deny' do
          expect(result).to contain_exactly(
            include(action: action, matched_rule: have_attributes(type: 'package_version'))
          )
        end

        context 'with a sibling policy that blocks the package' do
          before do
            create_policy_at(project_config, 'sibling-policy', [denied_mit_rule])
          end

          it 'does not lift the sibling, because the deny voids the allow' do
            expect(result_for('sibling-policy')).to include(action: :denied)
          end
        end
      end
    end

    context 'when the denied entry in the same policy excepts the allowed version' do
      before do
        create_policy_at(project_config, 'project-policy', [denied_mit_rule, {
          type: 'package_version',
          denied: [{ name: 'lodash', version: '4.*', exceptions: ['4.17.21'] }],
          allowed: [{ name: 'lodash', version: '4.17.21' }]
        }])
      end

      it 'lets the allowed entry lift the other rules' do
        expect(result_for('project-policy')).to allow_listed_by('project-policy')
      end
    end

    context 'when the allowed entry excepts the version' do
      before do
        create_policy_at(project_config, 'project-policy', [denied_mit_rule, {
          type: 'package_version',
          allowed: [{ name: 'lodash', version: '4.*', exceptions: ['4.17.21'] }]
        }])
      end

      it 'leaves the other rules in place' do
        expect(result_for('project-policy')).to include(action: :denied, matched_rule: have_attributes(type: 'license'))
      end
    end

    context 'when a top-level group policy allows the version' do
      before do
        create_policy_at(root_config, 'root-policy', [denied_mit_rule, allowed_lodash_rule])
        create_policy_at(subgroup_config, 'subgroup-policy', [denied_mit_rule])
        create_policy_at(project_config, 'project-policy', [denied_mit_rule])
      end

      it 'lifts rules at its own level and every level below' do
        expect(result).to contain_exactly(
          allow_listed_by('root-policy'), allow_listed_by('root-policy'), allow_listed_by('root-policy')
        )
      end

      context 'when a lower policy denies the version' do
        before do
          create_policy_at(project_config, 'project-deny-policy',
            [{ type: 'package_version', denied: [{ name: 'lodash', version: '4.17.21' }] }])
        end

        it 'keeps the lower deny' do
          expect(result_for('project-deny-policy')).to include(action: :denied)
        end
      end
    end

    context 'when a project policy allows the version' do
      before do
        create_policy_at(root_config, 'root-policy', [denied_mit_rule])
        create_policy_at(subgroup_config, 'subgroup-policy', [denied_mit_rule])
        create_policy_at(project_config, 'project-policy', [allowed_lodash_rule])
      end

      it 'does not lift rules in group policies', :aggregate_failures do
        expect(result_for('root-policy')).to include(action: :denied)
        expect(result_for('subgroup-policy')).to include(action: :denied)
        expect(result_for('project-policy')).to allow_listed_by('project-policy')
      end
    end

    context 'when a subgroup policy allows the version' do
      before do
        create_policy_at(root_config, 'root-policy', [denied_mit_rule])
        create_policy_at(subgroup_config, 'subgroup-policy', [allowed_lodash_rule])
        create_policy_at(subgroup_config, 'sibling-policy', [denied_mit_rule])
      end

      it 'lifts other policies at the same level but not the parent group', :aggregate_failures do
        expect(result_for('root-policy')).to include(action: :denied)
        expect(result_for('sibling-policy')).to allow_listed_by('subgroup-policy')
      end
    end

    context 'when a higher policy denies the version that a lower policy allows' do
      before do
        create_policy_at(root_config, 'root-policy',
          [{ type: 'package_version', denied: [{ name: 'lodash', version: '4.17.21' }] }])
        create_policy_at(project_config, 'project-policy', [allowed_lodash_rule])
      end

      it 'keeps the deny' do
        expect(result_for('root-policy')).to include(action: :denied)
      end
    end

    context 'with a group designated for centralized security policies' do
      let_it_be(:csp_group) { create(:group) }
      let_it_be(:csp_config) do
        create(:security_orchestration_policy_configuration, :namespace, namespace: csp_group)
      end

      before do
        create_policy_at(csp_config, 'csp-policy', [denied_mit_rule])
        create_policy_at(root_config, 'root-policy', [allowed_lodash_rule])
      end

      context 'when the group is designated' do
        before do
          create(:security_policy_settings, organization: project.organization, csp_namespace: csp_group)
        end

        it 'ranks it above every other group' do
          expect(result_for('csp-policy')).to include(action: :denied)
        end
      end

      context 'when the group is not designated' do
        it 'ranks it as another top-level group' do
          expect(result_for('csp-policy')).to allow_listed_by('root-policy')
        end

        it 'does not create a policy setting' do
          expect { result }.not_to change { Security::PolicySetting.count }
        end
      end
    end

    context 'when the allowed range cannot be compared with the version' do
      let(:version) { '4.x' }

      before do
        create_policy_at(project_config, 'project-policy',
          [denied_mit_rule, { type: 'package_version', allowed: [{ name: 'lodash', version: '>=4.0.0' }] }])
      end

      it 'does not lift any rule' do
        expect(result).to contain_exactly(include(action: :denied, matched_rule: have_attributes(type: 'license')))
      end
    end

    context 'when dependency_firewall_package_version is disabled' do
      before do
        stub_feature_flags(dependency_firewall_package_version: false)
        create_policy_at(project_config, 'project-policy', [denied_mit_rule, allowed_lodash_rule])
      end

      it 'does not lift any rule' do
        expect(result).to contain_exactly(include(action: :denied, matched_rule: have_attributes(type: 'license')))
      end
    end

    it 'does not add queries per policy when an allowed entry matches' do
      create_policy_at(root_config, 'root-policy', [allowed_lodash_rule])
      create_policy_at(project_config, 'project-policy', [denied_mit_rule])

      evaluate = -> do
        described_class.new(project, user).evaluate(name, purl_type: purl_type, version: version, licenses: licenses)
      end

      evaluate.call
      control = ActiveRecord::QueryRecorder.new(skip_cached: false) { evaluate.call }

      create_policy_at(subgroup_config, 'subgroup-policy', [denied_mit_rule])
      create_policy_at(project_config, 'second-project-policy', [denied_mit_rule])

      expect { evaluate.call }.not_to exceed_all_query_limit(control)
    end
  end
end
