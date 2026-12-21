# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::SecurityOrchestrationPolicies::PolicyStore::ImpactService, :policy_store,
  feature_category: :security_policy_management do
  include_context 'with policy store service authorization'
  include_context 'with policy store group containers'

  let_it_be(:compliant_project) { create(:project, group: group, only_allow_merge_if_pipeline_succeeds: true) }
  let_it_be(:violating_project) { create(:project, group: group, only_allow_merge_if_pipeline_succeeds: false) }
  let_it_be(:other_group_violating_project) do
    create(:project, group: other_group, only_allow_merge_if_pipeline_succeeds: false)
  end

  let(:setting_rule) do
    { 'type' => 'setting_validation', 'value' => { 'setting' => 'only_allow_merge_if_pipeline_succeeds',
                                                   'value' => true } }
  end

  let(:policy_attributes) { {} }
  let(:policy) do
    create_policy(
      organization_id: organization.id, name: 'Pipelines must succeed',
      trigger_type: 'project.scheduled_settings_drift_check', rules: [setting_rule], **policy_attributes
    )
  end

  let(:params) { { policy_id: policy.id.to_s } }

  subject(:service) { described_class.new(container: container, current_user: current_user, params: params) }

  describe '#execute' do
    it_behaves_like 'a service that requires policy authorization', :read_govern_policy
    it_behaves_like 'a service gated by the policy store experiment', :find

    def impact
      service.execute.payload[:impact]
    end

    it 'checks every project of the organization', :aggregate_failures do
      result = service.execute

      expect(result).to be_success
      expect(result.payload[:impact]).to have_attributes(
        projects_in_scope_count: 3, violating_count: 2, compliant_count: 1, complete: true, unavailable_reason: nil,
        violating_projects: [violating_project, other_group_violating_project]
      )
    end

    context 'with a policy a group of the organization owns' do
      let(:policy_attributes) { { namespace_id: group.id } }

      it 'checks the subtree of the group only', :aggregate_failures do
        expect(impact).to have_attributes(projects_in_scope_count: 2, violating_count: 1)
        expect(impact.violating_projects).to eq([violating_project])
      end
    end

    shared_examples 'a policy that is not found' do
      it 'returns not found without checking any project', :aggregate_failures do
        expect(Govern::PolicyEngine::Impact::Analysis).not_to receive(:new)

        result = service.execute

        expect(result).to be_error
        expect(result.reason).to eq(:not_found)
      end
    end

    context 'without a policy id, as for a policy that is not saved yet' do
      let(:params) { {} }

      it 'asks for the policy to be saved first', :aggregate_failures do
        expect(Govern::PolicyEngine::Impact::Analysis).not_to receive(:new)

        result = service.execute

        expect(result).to be_error
        expect(result.reason).to eq(:invalid)
        expect(result.message).to eq('Save the policy first to analyze its impact')
      end
    end

    context 'with the id of no policy' do
      let(:params) { { policy_id: non_existing_record_id.to_s } }

      it_behaves_like 'a policy that is not found'
    end

    context 'with an id that is not a number' do
      let(:params) { { policy_id: 'not-an-id' } }

      it_behaves_like 'a policy that is not found'
    end

    context 'with a policy of another organization' do
      let(:policy_attributes) { { organization_id: foreign_organization.id } }

      it_behaves_like 'a policy that is not found'
    end

    context 'with a group container' do
      let_it_be(:subgroup) { create(:group, parent: group) }
      let_it_be(:subgroup_violating_project) do
        create(:project, group: subgroup, only_allow_merge_if_pipeline_succeeds: false)
      end

      let(:container) { group }
      let(:current_user) { group_owner }
      let(:policy_attributes) { { namespace_id: group.id } }

      it 'checks the subtree of the group', :aggregate_failures do
        expect(impact).to have_attributes(projects_in_scope_count: 3, violating_count: 2)
        expect(impact.violating_projects).to eq([violating_project, subgroup_violating_project])
      end

      context 'with a policy of a descendant group' do
        let(:policy_attributes) { { namespace_id: subgroup.id } }

        it_behaves_like 'a policy that is not found'
      end

      context 'with a policy of another group' do
        let(:policy_attributes) { { namespace_id: other_group.id } }

        it_behaves_like 'a policy that is not found'
      end

      # Its analysis would walk every project of the organization.
      context 'with a policy the group inherits from the organization' do
        let(:policy_attributes) { {} }

        it_behaves_like 'a policy that is not found'
      end
    end

    context 'with an authored scope' do
      let(:policy_attributes) do
        { policy_scope: { 'projects' => { 'including' => [{ 'id' => violating_project.id }] } } }
      end

      it 'passes it to the dry run' do
        expect(impact).to have_attributes(projects_in_scope_count: 1, violating_count: 1)
      end

      context 'when the policy was saved before scope dimensions were recorded' do
        before do
          Govern::Policy.id_in(policy.id).update_all(scope_dimensions: nil)
        end

        it 'does not mistake the compiled scope for hand-written Rego' do
          expect(impact).to have_attributes(projects_in_scope_count: 1, unavailable_reason: nil)
        end
      end
    end

    context 'when an unscoped policy was saved before scope dimensions were recorded' do
      before do
        Govern::Policy.id_in(policy.id).update_all(scope_dimensions: nil)
      end

      it 'does not mistake the unscoped program for hand-written Rego' do
        expect(impact).to have_attributes(projects_in_scope_count: 3, unavailable_reason: nil)
      end
    end

    shared_examples 'an unavailable analysis' do |reason|
      it 'succeeds with zero counts and the reason, without checking any project', :aggregate_failures do
        expect(Govern::PolicyEngine::Impact::Analysis).not_to receive(:new)

        result = service.execute

        expect(result).to be_success
        expect(result.payload[:impact]).to have_attributes(
          projects_in_scope_count: 0, violating_count: 0, compliant_count: 0, complete: false,
          violating_projects: [], unavailable_reason: reason
        )
      end
    end

    context 'with a custom rule alongside the setting rule' do
      let(:policy_attributes) { { rules: [setting_rule, { 'type' => 'custom', 'value' => 'package governance' }] } }

      it_behaves_like 'an unavailable analysis', :mixed_rule_types
    end

    context 'with a rule kind the host cannot evaluate' do
      let(:policy_attributes) { { rules: [{ 'type' => 'custom', 'value' => 'package governance' }] } }

      it_behaves_like 'an unavailable analysis', :unsupported_rule_type
    end

    context 'when the policy was saved without violation details' do
      before do
        Govern::Policy.id_in(policy.id).update_all(violation_details: nil)
      end

      it_behaves_like 'an unavailable analysis', :violation_details_unavailable
    end

    context 'with a scope written in Rego' do
      let(:policy_attributes) { { scope_rego: 'package gitlab.scope' } }

      it_behaves_like 'an unavailable analysis', :scope_rego
    end

    # The editor words one reason, so the rules are reported before the scope.
    context 'with a rule kind the host cannot evaluate and a scope written in Rego' do
      let(:policy_attributes) do
        { rules: [{ 'type' => 'custom', 'value' => 'package governance' }], scope_rego: 'package gitlab.scope' }
      end

      it_behaves_like 'an unavailable analysis', :unsupported_rule_type
    end

    context 'with a scope on a security attribute' do
      let(:policy_attributes) { { policy_scope: { 'business_impact' => { 'including' => [1] } } } }

      it_behaves_like 'an unavailable analysis', :security_attributes
    end

    context 'with a scope that combines projects and groups' do
      let(:combined_scope) do
        { 'projects' => { 'including' => [{ 'id' => violating_project.id }] },
          'groups' => { 'including' => [{ 'id' => other_group.id }] } }
      end

      let(:policy_attributes) { { policy_scope: combined_scope } }

      it_behaves_like 'an unavailable analysis', :combined_inclusions

      context 'when the scope matches any of them, which the resolver unions exactly' do
        let(:policy_attributes) { { policy_scope: combined_scope.merge('match_mode' => 'any') } }

        it 'checks the union', :aggregate_failures do
          expect(impact).to have_attributes(projects_in_scope_count: 2, violating_count: 2, complete: true)
          expect(impact.violating_projects).to match_array([violating_project, other_group_violating_project])
        end
      end
    end

    context 'with a project container, which the read services accept' do
      let(:container) { violating_project }
      let(:current_user) { group_owner }

      it 'is refused as unsupported rather than widened to the organization', :aggregate_failures do
        expect(Govern::PolicyEngine::Impact::Analysis).not_to receive(:new)

        result = service.execute

        expect(result).to be_error
        expect(result.reason).to eq(:unsupported_container)
        expect(result.message).to eq(
          'Impact analysis is not available for a project. Preview the policy from its group or organization.'
        )
      end

      context 'when the user cannot read the policies of the project' do
        let(:current_user) { non_owner }

        it 'is forbidden before it is unsupported' do
          expect(service.execute.reason).to eq(:forbidden)
        end
      end
    end

    context 'on GitLab.com, for an organization that is not the default one',
      :saas_policy_store_default_organization_isolation do
      it 'checks every project of the organization' do
        expect(impact).to have_attributes(projects_in_scope_count: 3, violating_count: 2, complete: true)
      end
    end

    context 'when the organization is the default one' do
      include_context 'with the default organization as the policy store container'

      let_it_be(:default_organization_project) do
        create(:project, group: default_organization_group, only_allow_merge_if_pipeline_succeeds: false)
      end

      let(:policy_attributes) { { organization_id: default_organization.id } }

      context 'on GitLab.com, where the default organization holds every tenant',
        :saas_policy_store_default_organization_isolation do
        it 'is refused as unsupported without checking any project', :aggregate_failures do
          expect(Govern::PolicyEngine::Impact::Analysis).not_to receive(:new)

          result = service.execute

          expect(result).to be_error
          expect(result.reason).to eq(:unsupported_container)
          expect(result.message).to eq(
            'Impact analysis is not available for the default organization. Preview the policy from a group.'
          )
        end

        context 'with a group container' do
          let(:container) { default_organization_group }
          let(:policy_attributes) do
            { organization_id: default_organization.id, namespace_id: default_organization_group.id }
          end

          it 'checks the subtree of the group' do
            expect(impact).to have_attributes(projects_in_scope_count: 1, violating_count: 1)
          end
        end
      end

      context 'on a self-managed instance' do
        it 'checks every project of the organization' do
          expect(impact).to have_attributes(projects_in_scope_count: 1, violating_count: 1, complete: true)
        end
      end
    end

    context 'when the user has run too many analyses' do
      before do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:govern_policy_impact, scope: { user: current_user }).and_return(true)
      end

      it 'is rate limited without checking any project', :aggregate_failures do
        expect(Govern::PolicyEngine::Impact::Analysis).not_to receive(:new)

        result = service.execute

        expect(result).to be_error
        expect(result.reason).to eq(:rate_limited)
      end

      context 'with an unavailable analysis, which reads nothing' do
        let(:policy_attributes) { { scope_rego: 'package gitlab.scope' } }

        it 'is not counted against the limit' do
          expect(service.execute).to be_success
        end
      end
    end
  end
end
