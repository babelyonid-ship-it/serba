# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::CreateAuditEventsService, feature_category: :dependency_firewall do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user) }

  let(:purl) { 'pkg:npm/lodash@4.17.21' }
  let(:operation) { Security::DependencyFirewall::EnforcementService::PACKAGE_DOWNLOAD }
  let(:result) { {} }
  let(:event_type) { :allowed }

  subject(:service) do
    described_class.new(
      project: project,
      purl: purl,
      operation: operation,
      result: result,
      author: user,
      event_type: event_type
    )
  end

  def build_rule(attributes)
    Security::DependencyFirewallPolicies::Rule.by_type(attributes)
  end

  describe '.operation_label' do
    using RSpec::Parameterized::TableSyntax

    where(:operation_constant, :label) do
      :PACKAGE_DOWNLOAD  | 'package download'
      :PACKAGE_UPLOAD    | 'package upload'
      :CONTAINER_PULL    | 'container pull'
      :CONTAINER_PUSH    | 'container push'
      :PACKAGE_FORWARDED | 'operation'
    end

    with_them do
      it 'returns the readable label' do
        operation = Security::DependencyFirewall::EnforcementService.const_get(operation_constant, false)

        expect(described_class.operation_label(operation)).to eq(label)
      end
    end
  end

  describe '#execute' do
    context 'when project is nil' do
      subject(:service) do
        described_class.new(
          project: nil, purl: purl, operation: operation,
          result: result, author: user, event_type: :allowed
        )
      end

      it 'records nothing and returns an error', :aggregate_failures do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        expect(service.execute).to have_attributes(status: :error, reason: :no_project)
      end
    end

    context 'when event_type is :allowed' do
      let(:event_type) { :allowed }

      it 'creates a dependency_firewall_allowed audit event' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: 'dependency_firewall_allowed',
            author: user,
            scope: project,
            target: project,
            message: "Allowed package download for dependency #{purl}",
            additional_details: hash_including(
              purl: purl,
              operation: 'package download',
              matched_rule: nil,
              policy_name: nil,
              policies_evaluated: nil
            )
          )
        )

        service.execute
      end
    end

    context 'when allowed because a user bypassed the policy' do
      let(:event_type) { :allowed }
      let(:result) { { reason: :user_bypassed, policy_name: 'Block Copyleft' } }

      it 'notes the user bypass and the policy in the message' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            message: %(Allowed package download for dependency #{purl} (bypassed by user via "Block Copyleft"))
          )
        )

        service.execute
      end
    end

    context 'when allowed because an access token bypassed the policy' do
      let(:event_type) { :allowed }
      let(:result) { { reason: :token_bypassed, policy_name: 'Block Copyleft' } }

      it 'notes the access token bypass and the policy in the message' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            message: %(Allowed package download for dependency #{purl} (bypassed by access token via "Block Copyleft"))
          )
        )

        service.execute
      end
    end

    context 'when allowed because the purl is in the policy exceptions' do
      let(:event_type) { :allowed }
      let(:result) { { reason: :exception, policy_name: 'Block Copyleft' } }

      it 'notes the exception and the policy in the message' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            message: %(Allowed package download for dependency #{purl} (allowed by "Block Copyleft" exception))
          )
        )

        service.execute
      end
    end

    context 'when allowed by an allowed package_version entry' do
      let(:event_type) { :allowed }
      let(:allowed_by) { { policy_name: 'Group policy', name: 'lodash', version: '4.17.21', reason: 'Approved' } }
      let(:result) { { reason: :allow_listed, policy_name: 'Block Copyleft', details: { allowed_by: allowed_by } } }

      it 'names the policy and the entry that let the package through' do
        suffix = %((allowed by "Group policy" allow entry lodash 4.17.21: Approved))

        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            message: "Allowed package download for dependency #{purl} #{suffix}",
            additional_details: hash_including(allowed_by: allowed_by)
          )
        )

        service.execute
      end

      context 'when the entry has no reason' do
        let(:allowed_by) { { policy_name: 'Group policy', name: 'lodash', version: '4.17.21' } }

        it 'ends the message with the entry version' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(
              message: "Allowed package download for dependency #{purl} " \
                '(allowed by "Group policy" allow entry lodash 4.17.21)'
            )
          )

          service.execute
        end
      end

      context 'when the entry lifted rules in other policies' do
        let(:license_rule) { Security::DependencyFirewallPolicies::Rule.by_type({ type: 'license', denied: [{ name: 'MIT' }] }) }
        let(:malicious_rule) { Security::DependencyFirewallPolicies::Rule.by_type({ type: 'malicious', denied: [{ is_malicious: true }] }) }
        let(:result) do
          {
            reason: :allow_listed, policy_name: 'Block Copyleft',
            details: {
              allowed_by: allowed_by,
              lifted_rules: [
                { policy_name: 'Warn list', action: :warned, rule: license_rule },
                { policy_name: 'Group policy', action: :denied, rule: malicious_rule }
              ]
            }
          }
        end

        it 'names each lifted rule in the message and the details' do
          suffix = '(allowed by "Group policy" allow entry lodash 4.17.21: Approved, ' \
            'lifting the "Warn list" license rule ' \
            'and the "Group policy" malicious package rule)'

          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(
              message: "Allowed package download for dependency #{purl} #{suffix}",
              additional_details: hash_including(
                lifted_rules: [
                  { policy_name: 'Warn list', action: :warned, rule: { type: 'license', denied: [{ name: 'MIT' }] } },
                  {
                    policy_name: 'Group policy', action: :denied,
                    rule: { type: 'malicious', denied: [{ is_malicious: true }] }
                  }
                ]
              )
            )
          )

          service.execute
        end

        it 'keeps the message in English whatever the request locale' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(message: a_string_including('license rule and the "Group policy" malicious package rule'))
          )

          ::Gitlab::I18n.with_locale(:es) { service.execute }
        end
      end
    end

    context 'when allowed for a non-notable reason' do
      let(:event_type) { :allowed }
      let(:result) { { reason: :evaluation, policy_name: 'Block Copyleft' } }

      it 'uses the generic allowed message without a reason suffix' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(message: "Allowed package download for dependency #{purl}")
        )

        service.execute
      end
    end

    context 'when event_type is :blocked' do
      let(:event_type) { :blocked }
      let(:matched_rule_attributes) do
        { type: 'license', denied: [{ name: 'GPL-3.0-only' }, { name: 'AGPL-3.0-only' }] }
      end

      let(:result) do
        {
          policy_name: 'Block Copyleft',
          matched_rule: build_rule(matched_rule_attributes),
          policies_evaluated: 1
        }
      end

      it 'creates a dependency_firewall_blocked audit event' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(name: 'dependency_firewall_blocked')
        )

        service.execute
      end

      it 'includes matched_rule and policy_name in additional_details' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            additional_details: hash_including(
              policy_name: 'Block Copyleft',
              matched_rule: matched_rule_attributes
            )
          )
        )

        service.execute
      end

      it 'builds a message describing the denied licenses' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            message: "Blocked package download for dependency #{purl} " \
              "due to Block Copyleft violation (licenses: GPL-3.0-only, AGPL-3.0-only)"
          )
        )

        service.execute
      end
    end

    context 'when event_type is :warned' do
      let(:event_type) { :warned }
      let(:result) do
        {
          policy_name: 'Advisory Policy',
          matched_rule: build_rule({ type: 'license', denied: [{ name: 'Apache-2.0' }] })
        }
      end

      it 'creates a dependency_firewall_warned audit event' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(name: 'dependency_firewall_warned')
        )

        service.execute
      end

      it 'builds an advisory message with the denied license' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            message: "Warning: policy matched for package download of dependency #{purl} " \
              "(Advisory Policy) (licenses: Apache-2.0)"
          )
        )

        service.execute
      end
    end

    context 'when a license rule matches via an allowed-list (no denied licenses)' do
      let(:result) do
        {
          policy_name: 'Allow permissive licenses',
          matched_rule: build_rule({ type: 'license', allowed: [{ name: 'MIT' }] })
        }
      end

      where(:event_type, :expected_message) do
        [
          [:blocked, "Blocked package download for dependency %{purl} due to Allow permissive licenses violation"],
          [:warned,  "Warning: policy matched for package download of dependency %{purl} (Allow permissive licenses)"]
        ]
      end

      with_them do
        it 'omits the licenses suffix instead of rendering an empty one' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(message: format(expected_message, purl: purl))
          )

          service.execute
        end
      end
    end

    context 'when a risk_severity rule blocks' do
      let(:event_type) { :blocked }
      let(:rule) { build_rule({ type: 'risk_severity', denied: [{ severity: 'high', threshold: 1 }] }) }
      let(:result) do
        { action: :denied, reason: :evaluation, policy_name: 'deny-high-volume', matched_rule: rule,
          details: { exceeded: [{ severity: 'high', count: 2, threshold: 1 }] } }
      end

      it 'records the tally as a structured field and in the message' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: 'dependency_firewall_blocked',
            message: a_string_including('(high: 2 of 1)'),
            additional_details: hash_including(
              policy_name: 'deny-high-volume',
              exceeded_severities: [{ severity: 'high', count: 2, threshold: 1 }]
            )
          )
        )

        service.execute
      end
    end

    context 'when a risk_severity rule warns' do
      let(:event_type) { :warned }
      let(:rule) { build_rule({ type: 'risk_severity', denied: [{ severity: 'high', threshold: 1 }] }) }
      let(:result) do
        { action: :warned, reason: :evaluation, policy_name: 'warn-high-volume', matched_rule: rule,
          details: { exceeded: [{ severity: 'high', count: 2, threshold: 1 }] } }
      end

      it 'records the tally on the warning event too' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: 'dependency_firewall_warned',
            message: a_string_including('(high: 2 of 1)'),
            additional_details: hash_including(
              exceeded_severities: [{ severity: 'high', count: 2, threshold: 1 }]
            )
          )
        )

        service.execute
      end
    end

    # Unlike the mocked examples above, this one lets the real Auditor run and asserts the
    # persisted event, so a change in how Auditor consumes the context cannot pass unnoticed.
    context 'when a risk_severity block is audited end to end' do
      let(:event_type) { :blocked }
      let(:rule) { build_rule({ type: 'risk_severity', denied: [{ severity: 'high', threshold: 1 }] }) }
      let(:result) do
        { action: :denied, reason: :evaluation, policy_name: 'deny-high-volume', matched_rule: rule,
          details: { exceeded: [{ severity: 'high', count: 2, threshold: 1 }] } }
      end

      before do
        stub_licensed_features(audit_events: true)
      end

      it 'persists the audit event with the full message and the tally', :aggregate_failures do
        expect { service.execute }.to change { AuditEvents::ProjectAuditEvent.count }.by(1)

        event = AuditEvents::ProjectAuditEvent.last
        expect(event.details[:custom_message]).to eq(
          "Blocked package download for dependency #{purl} due to deny-high-volume violation (high: 2 of 1)"
        )
        expect(event.details[:exceeded_severities]).to match_array([{ severity: 'high', count: 2, threshold: 1 }])
      end
    end

    # The evaluator never emits an empty exceeded array, but the result is a plain hash this
    # service takes as input, so the fallback is pinned: an empty tally falls through to the
    # rule-type dispatch, which knows no risk_severity branch and renders no suffix.
    context 'when a risk_severity result carries an empty exceeded array' do
      let(:event_type) { :blocked }
      let(:rule) { build_rule({ type: 'risk_severity', denied: [{ severity: 'high', threshold: 1 }] }) }
      let(:result) do
        { action: :denied, reason: :evaluation, policy_name: 'deny-high-volume', matched_rule: rule,
          details: { exceeded: [] } }
      end

      it 'renders no suffix' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            message: "Blocked package download for dependency #{purl} due to deny-high-volume violation"
          )
        )

        service.execute
      end
    end

    context 'when an age rule matches' do
      using RSpec::Parameterized::TableSyntax

      let(:rule) { build_rule({ type: 'age', denied: [{ newer_than: 3 }] }) }
      let(:result) do
        { action: action, reason: :evaluation, policy_name: 'age-policy', matched_rule: rule,
          details: { reason: age_reason, age: age } }
      end

      let(:too_new_reason) { 'published 2026-12-08 09:30 UTC, allowed from 2026-12-11 09:30 UTC (minimum age 3 days)' }
      let(:syncing_reason) { 'release dates are still syncing (minimum age 3 days)' }
      let(:blocked_message) do
        "Blocked package download for dependency #{purl} due to age-policy violation (#{too_new_reason})"
      end

      let(:warned_message) do
        "Warning: policy matched for package download of dependency #{purl} (age-policy) (#{syncing_reason})"
      end

      let(:too_new_age) do
        { published_at: '2026-12-08T09:30:00Z', allowed_from: '2026-12-11T09:30:00Z', min_age_days: 3,
          release_date_status: 'found' }
      end

      let(:syncing_age) { { min_age_days: 3, release_date_status: 'sync_pending' } }

      where(:event_type, :action, :age_reason, :message, :age) do
        :blocked | :denied | ref(:too_new_reason) | ref(:blocked_message) | ref(:too_new_age)
        :warned  | :warned | ref(:syncing_reason) | ref(:warned_message)  | ref(:syncing_age)
      end

      with_them do
        it 'records the age details and adds the age reason to the message' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(
              name: "dependency_firewall_#{event_type}",
              message: message,
              additional_details: hash_including(policy_name: 'age-policy', age: age)
            )
          )

          service.execute
        end
      end
    end

    context 'when a package_version deny entry matches' do
      using RSpec::Parameterized::TableSyntax

      let(:purl) { 'pkg:npm/lodash@4.17.20' }
      let(:rule_attributes) do
        { type: 'package_version', denied: [{ name: 'lodash', version: '4.17.20', reason: 'Known bad' }] }
      end

      let(:result) do
        { action: action, reason: :evaluation, policy_name: 'Baseline', matched_rule: build_rule(rule_attributes),
          details: rule_details }
      end

      let(:rule_details) do
        { reason: 'Known bad', denied_by: { name: 'lodash', version: '4.17.20', reason: 'Known bad' } }
      end

      let(:denied_by) { { policy_name: 'Baseline', name: 'lodash', version: '4.17.20', reason: 'Known bad' } }
      let(:blocked_message) do
        "Blocked package download for dependency #{purl} due to Baseline violation " \
          '(denied by "Baseline" deny entry lodash 4.17.20: Known bad)'
      end

      let(:warned_message) do
        "Warning: policy matched for package download of dependency #{purl} (Baseline) " \
          '(denied by "Baseline" deny entry lodash 4.17.20: Known bad)'
      end

      where(:event_type, :action, :message) do
        :blocked | :denied | ref(:blocked_message)
        :warned  | :warned | ref(:warned_message)
      end

      with_them do
        it 'records the entry and names it in the message' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(
              name: "dependency_firewall_#{event_type}",
              message: message,
              additional_details: hash_including(denied_by: denied_by, matched_rule: rule_attributes)
            )
          )

          service.execute
        end

        it 'replays the same message and details from the cached event' do
          allow(::Gitlab::Audit::Auditor).to receive(:audit)
          stored = Gitlab::Json::SafeParser.parse(Gitlab::Json.dump(service.execute.payload))

          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(
              message: "#{message} (from cache)",
              additional_details: hash_including(denied_by: denied_by)
            )
          )

          described_class.new(project: project, purl: purl, operation: operation, author: user,
            event_type: event_type, cached_event: { message: stored['message'], details: stored['details'] }).execute
        end
      end

      context 'when the entry has no reason' do
        let(:event_type) { :blocked }
        let(:action) { :denied }
        let(:rule_details) { { denied_by: { name: 'lodash', version: '4.17.20' } } }

        it 'leaves the reason out of the details and the message' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(
              message: "Blocked package download for dependency #{purl} due to Baseline violation " \
                '(denied by "Baseline" deny entry lodash 4.17.20)',
              additional_details: hash_including(denied_by: { policy_name: 'Baseline', name: 'lodash',
                                                              version: '4.17.20' })
            )
          )

          service.execute
        end
      end
    end

    context 'when an age rule result carries no reason' do
      let(:event_type) { :blocked }
      let(:result) do
        { action: :denied, reason: :evaluation, policy_name: 'age-policy',
          matched_rule: build_rule({ type: 'age', denied: [{ newer_than: 3 }] }), details: {} }
      end

      it 'renders no suffix' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(message: "Blocked package download for dependency #{purl} due to age-policy violation")
        )

        service.execute
      end
    end

    context 'when event_type is unknown' do
      let(:event_type) { :unknown_type }

      before do
        allow(::Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it 'does not audit' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        service.execute
      end

      it 'tracks an ArgumentError' do
        service.execute

        expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(an_instance_of(ArgumentError), project_id: project.id, purl: purl)
      end
    end

    context 'when author is nil' do
      subject(:service) do
        described_class.new(
          project: project, purl: purl, operation: operation,
          result: result, author: nil, event_type: :allowed
        )
      end

      it 'falls back to UnauthenticatedAuthor' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(author: an_instance_of(::Gitlab::Audit::UnauthenticatedAuthor))
        )

        service.execute
      end
    end

    context 'with operation labels' do
      where(:op_constant, :expected_label) do
        [
          [Security::DependencyFirewall::EnforcementService::PACKAGE_DOWNLOAD, 'package download'],
          [Security::DependencyFirewall::EnforcementService::PACKAGE_UPLOAD,   'package upload'],
          [Security::DependencyFirewall::EnforcementService::CONTAINER_PULL,   'container pull'],
          [Security::DependencyFirewall::EnforcementService::CONTAINER_PUSH,   'container push']
        ]
      end

      with_them do
        it 'uses the correct label in additional_details' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(additional_details: hash_including(operation: expected_label))
          )

          described_class.new(
            project: project, purl: purl, operation: op_constant,
            result: result, author: user, event_type: :allowed
          ).execute
        end
      end
    end

    context 'when a session id is supplied' do
      subject(:service) do
        described_class.new(
          project: project, purl: purl, operation: operation,
          result: result, author: user, event_type: event_type, session_id: 'run-abc-123'
        )
      end

      where(:event_type, :result) do
        [
          [:allowed, {}],
          [:blocked, { policy_name: 'Block Copyleft' }],
          [:warned, { policy_name: 'Advisory Policy' }],
          [:allowed, { reason: :user_bypassed, policy_name: 'Block Copyleft' }]
        ]
      end

      with_them do
        it 'includes it in additional_details' do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(additional_details: hash_including(session_id: 'run-abc-123'))
          )

          service.execute
        end
      end
    end

    context 'when no session id is supplied' do
      it 'omits the key rather than passing a null value' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(additional_details: hash_excluding(:session_id))
        )

        service.execute
      end
    end

    it 'returns the recorded message and details without the session id', :aggregate_failures do
      service = described_class.new(project: project, purl: purl, operation: operation, author: user,
        event_type: :allowed, session_id: 'run-abc-123')

      response = service.execute

      expect(response).to be_success
      expect(response.payload).to eq(
        message: "Allowed package download for dependency #{purl}",
        details: { purl: purl, operation: 'package download', matched_rule: nil, policy_name: nil,
                   exceeded_severities: nil, age: nil, policies_evaluated: nil }
      )
    end

    context 'with a cached event' do
      let_it_be(:other_user) { create(:user) }

      let(:cached_event) do
        { message: "Blocked package download for dependency #{purl} due to Block Policy violation",
          details: { 'purl' => purl, 'policy_name' => 'Block Policy' } }
      end

      subject(:service) do
        described_class.new(project: project, purl: purl, operation: operation, author: other_user,
          event_type: :blocked, session_id: 'run-abc-123', cached_event: cached_event)
      end

      it 'records the cached event as the current author and session, marked as from the cache' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: 'dependency_firewall_blocked',
            author: other_user,
            message: "Blocked package download for dependency #{purl} due to Block Policy violation (from cache)",
            additional_details: { purl: purl, policy_name: 'Block Policy', session_id: 'run-abc-123' }
          )
        )

        service.execute
      end
    end

    context 'when Auditor raises an error' do
      before do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_raise(StandardError, 'audit failed')
        allow(::Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it 'does not propagate the error' do
        expect { service.execute }.not_to raise_error
      end

      it 'returns an error' do
        expect(service.execute).to have_attributes(status: :error, reason: :audit_failed)
      end

      it 'tracks the exception' do
        service.execute

        expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(an_instance_of(StandardError), project_id: project.id, purl: purl)
      end
    end
  end
end
