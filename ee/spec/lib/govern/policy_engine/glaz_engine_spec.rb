# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::GlazEngine, feature_category: :security_policy_management do
  let_it_be(:organization) { create(:organization) }
  let_it_be(:project) { create(:project, organization: organization) }

  let(:trigger) { Gitlab::PolicyStore::Triggers::PROJECT_SETTINGS_CHANGE_REQUESTED }
  let(:context) { Govern::PolicyEngine::ProjectSettingsContext.build(project: project, trigger: trigger) }
  let(:resource) { "organizations/#{organization.id}/projects/#{project.id}" }
  let(:platform_policy_id) { '0193a0c2-7b1e-7cc0-8a4f-3b5c2d1e0f9a' }

  subject(:glaz_engine) { described_class.new(organization) }

  def payload(id, organization_id: organization.id)
    {
      id: id,
      name: "policy #{id}",
      trigger_type: trigger,
      organization_id: organization_id,
      namespace_id: nil,
      mode: 'enforce',
      scope_rego: nil,
      scope_dimensions: [],
      policy_rego: "package govern\n\nviolation contains {\"msg\": \"always\"} if { true }",
      actions: [],
      violation_details: nil
    }
  end

  def evaluate(policies)
    glaz_engine.evaluate(
      trigger: trigger, context: context, principal: 'users/1', resource: resource, policies: policies
    )
  end

  describe '#evaluate' do
    context 'with the real engine' do
      it 'decides Policy Store and Policy Platform policies under the ids they were handed over with' do
        response = evaluate([payload(7), payload(platform_policy_id, organization_id: organization.uuid)])

        expect(response[:decisions]).to contain_exactly(
          a_hash_including(policy_id: 7, matched: true, error: nil),
          a_hash_including(policy_id: platform_policy_id, matched: true, error: nil)
        )
      end

      it 'refuses a policy of another organization' do
        expect { evaluate([payload(7, organization_id: non_existing_record_id)]) }
          .to raise_error(ArgumentError, /organization_id/)
      end
    end

    context 'with an engine double' do
      let(:engine) { instance_double(Gitlab::Glaz::GovernPolicyEngine, endpoint: nil) }

      before do
        allow(Gitlab::Glaz).to receive(:govern_policy_engine).and_return(engine)
      end

      it 'hands an Integer id over as a UUIDv7 derived from it, and the organization by its UUID' do
        expect(engine).to receive(:evaluate).with(
          hash_including(policies: [hash_including(id: '00000000-0000-7000-8000-00000000002a',
            organization_id: organization.uuid)])
        ).and_return(decisions: [], undecided_policy_ids: [], identifier: 'id')

        evaluate([payload(42)])
      end

      it 'maps undecided ids back to the ids handed over' do
        allow(engine).to receive(:evaluate).and_return(
          decisions: [{ policy_id: '00000000-0000-7000-8000-00000000002a', error: 'boom' }],
          undecided_policy_ids: ['00000000-0000-7000-8000-00000000002a'],
          identifier: 'id'
        )

        expect(evaluate([payload(42)])).to include(
          decisions: [{ policy_id: 42, error: 'boom' }], undecided_policy_ids: [42]
        )
      end

      it 'refuses an Integer id too large to derive a UUID from' do
        expect { evaluate([payload(described_class::MAX_DERIVED_ID + 1)]) }
          .to raise_error(ArgumentError, /out of the derivable range/)
      end

      context 'without policies handed over' do
        let(:token) { 'minted-token' }

        it 'fetches them with a token minted for the organization when the engine has a store' do
          allow(engine).to receive(:endpoint).and_return('https://policy-platform.example:443')
          allow(Govern::PolicyPlatform::Token).to receive(:for_fetch).with(organization: organization).and_return(token)

          expect(engine).to receive(:evaluate).with(
            hash_including(store_authorization: "Bearer #{token}")
          ).and_return(decisions: [], undecided_policy_ids: [], identifier: 'id')

          evaluate(nil)
        end

        it 'raises a failed mint without calling the engine, so the caller fails closed' do
          allow(engine).to receive(:endpoint).and_return('https://policy-platform.example:443')
          allow(Govern::PolicyPlatform::Token).to receive(:for_fetch)
            .and_raise(Govern::PolicyPlatform::Token::MintFailed, 'no token')
          expect(engine).not_to receive(:evaluate)

          expect { evaluate(nil) }.to raise_error(Govern::PolicyPlatform::Token::MintFailed)
        end

        it 'mints no token when the engine has no store' do
          expect(Govern::PolicyPlatform::Token).not_to receive(:for_fetch)
          expect(engine).to receive(:evaluate).with(hash_including(store_authorization: nil))
            .and_return(decisions: [], undecided_policy_ids: [], identifier: 'id')

          evaluate(nil)
        end
      end
    end
  end

  describe '#evaluate_dry_run' do
    it 'maps decisions back to the ids handed over' do
      response = glaz_engine.evaluate_dry_run(
        trigger: trigger, context: context, principal: 'users/1', resource: resource, policies: [payload(7)]
      )

      expect(response).to include(dry_run: true, decisions: [a_hash_including(policy_id: 7, matched: true)])
    end
  end

  describe '#list_policies' do
    it 'maps each row back to the id handed over' do
      response = glaz_engine.list_policies(trigger: trigger, context: context, policies: [payload(7)])

      expect(response[:policies]).to contain_exactly(a_hash_including(policy_id: 7, applicability: 'applies'))
    end
  end
end
