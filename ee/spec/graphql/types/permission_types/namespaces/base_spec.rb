# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::PermissionTypes::Namespaces::Base, feature_category: :groups_and_projects do
  include GraphqlHelpers
  using RSpec::Parameterized::TableSyntax

  specify do
    expected_permissions = [:bulk_admin_epic, :create_epic, :create_test_case, :generate_description,
      :create_govern_policy, :create_security_policy, :modify_security_policy,
      :update_security_orchestration_policy_project]

    expected_permissions.each do |permission|
      expect(described_class).to have_graphql_field(permission)
    end
  end

  describe 'security policy abilities', feature_category: :security_policy_management do
    include Security::PolicyCspHelpers

    let_it_be(:owner) { create(:user, :with_namespace) }
    let_it_be(:maintainer) { create(:user) }

    let_it_be(:pushable_policy_project) { create(:project, :private, maintainers: owner) }
    let_it_be(:unpushable_policy_project) { create(:project, :private) }

    let_it_be(:group) { create(:group, owners: owner, maintainers: maintainer) }
    let_it_be(:group_with_policy_project) { create(:group, owners: owner, maintainers: maintainer) }
    let_it_be(:group_with_unpushable_policy_project) { create(:group, owners: owner, maintainers: maintainer) }

    let_it_be(:project) { create(:project, group: group) }
    let_it_be(:project_with_policy_project) { create(:project, group: group) }
    let_it_be(:project_with_unpushable_policy_project) { create(:project, group: group) }

    let_it_be(:personal_namespace) { owner.namespace }

    let(:security_policy_fields) do
      %i[create_security_policy modify_security_policy update_security_orchestration_policy_project]
    end

    let(:all_fields) { [:create_govern_policy, *security_policy_fields] }

    before_all do
      create(:security_orchestration_policy_configuration, :namespace,
        namespace: group_with_policy_project, security_policy_management_project: pushable_policy_project)
      create(:security_orchestration_policy_configuration, :namespace,
        namespace: group_with_unpushable_policy_project,
        security_policy_management_project: unpushable_policy_project)
      create(:security_orchestration_policy_configuration,
        project: project_with_policy_project, security_policy_management_project: pushable_policy_project)
      create(:security_orchestration_policy_configuration,
        project: project_with_unpushable_policy_project,
        security_policy_management_project: unpushable_policy_project)
    end

    before do
      stub_licensed_features(security_orchestration_policies: true)
    end

    def resolve(field, namespace, user)
      resolve_field(field, namespace, current_user: user, object_type: described_class)
    end

    def namespace_for(container)
      container.is_a?(Project) ? container.project_namespace : container
    end

    describe 'per ability, for a user who holds it and one who does not' do
      where(:container, :field, :user, :expected) do
        ref(:group)                     | :create_security_policy                       | ref(:owner)      | true
        ref(:group)                     | :create_security_policy                       | ref(:maintainer) | false
        ref(:group_with_policy_project) | :modify_security_policy                       | ref(:owner)      | true
        ref(:group_with_policy_project) | :modify_security_policy                       | ref(:maintainer) | false
        ref(:group)                     | :update_security_orchestration_policy_project | ref(:owner)      | true
        ref(:group)                     | :update_security_orchestration_policy_project | ref(:maintainer) | false

        ref(:project)                     | :create_security_policy                       | ref(:owner)      | true
        ref(:project)                     | :create_security_policy                       | ref(:maintainer) | false
        ref(:project_with_policy_project) | :modify_security_policy                       | ref(:owner)      | true
        ref(:project_with_policy_project) | :modify_security_policy                       | ref(:maintainer) | false
        ref(:project)                     | :update_security_orchestration_policy_project | ref(:owner)      | true
        ref(:project)                     | :update_security_orchestration_policy_project | ref(:maintainer) | false
      end

      with_them do
        it 'resolves the ability for the current user' do
          expect(resolve(field, namespace_for(container), user)).to be(expected)
        end
      end
    end

    describe 'on a project namespace' do
      where(:container, :user) do
        ref(:project)                                | ref(:owner)
        ref(:project)                                | ref(:maintainer)
        ref(:project_with_policy_project)            | ref(:owner)
        ref(:project_with_policy_project)            | ref(:maintainer)
        ref(:project_with_unpushable_policy_project) | ref(:owner)
        ref(:project_with_unpushable_policy_project) | ref(:maintainer)
      end

      with_them do
        it 'equals the ability on the project for every field', :aggregate_failures do
          all_fields.each do |field|
            expect(resolve(field, container.project_namespace, user))
              .to be(Ability.allowed?(user, field, container)), "expected #{field} to match the project ability"
          end
        end
      end
    end

    describe 'createSecurityPolicy and modifySecurityPolicy' do
      where(:container, :expected_create, :expected_modify) do
        ref(:group)                                  | true  | false
        ref(:group_with_policy_project)              | false | true
        ref(:group_with_unpushable_policy_project)   | false | false
        ref(:project)                                | true  | false
        ref(:project_with_policy_project)            | false | true
        ref(:project_with_unpushable_policy_project) | false | false
      end

      with_them do
        let(:namespace) { namespace_for(container) }

        it 'reports each ability and never both', :aggregate_failures do
          create_value = resolve(:create_security_policy, namespace, owner)
          modify_value = resolve(:modify_security_policy, namespace, owner)

          expect([create_value, modify_value]).to eq([expected_create, expected_modify])
          expect(create_value && modify_value).to be(false)
        end
      end
    end

    describe 'updateSecurityOrchestrationPolicyProject on a CSP group' do
      let_it_be_with_refind(:csp_group) { create(:group, owners: owner) }
      let_it_be_with_refind(:other_group) { create(:group, owners: owner) }

      before do
        stub_csp_group(csp_group)
      end

      it 'is false for an owner of the CSP group although the owner holds the ability',
        :aggregate_failures do
        expect(Ability.allowed?(owner, :update_security_orchestration_policy_project, csp_group)).to be(true)

        expect(resolve(:update_security_orchestration_policy_project, csp_group, owner)).to be(false)
      end

      it 'is true for the same owner on a group that is not the CSP group' do
        expect(resolve(:update_security_orchestration_policy_project, other_group, owner)).to be(true)
      end
    end

    describe 'createGovernPolicy' do
      include_context 'with the policy store experiment active'

      let_it_be(:policy_store_group, reload: true) { create(:group, owners: owner, maintainers: maintainer) }
      let_it_be(:policy_store_project) { create(:project, group: policy_store_group) }

      before_all do
        opt_root_group_into_policy_store!(policy_store_group)
      end

      it 'is true for a group owner with the policy store experiment active' do
        expect(resolve(:create_govern_policy, policy_store_group, owner)).to be(true)
      end

      it 'is false for a group maintainer' do
        expect(resolve(:create_govern_policy, policy_store_group, maintainer)).to be(false)
      end

      it 'is false on a project namespace' do
        expect(resolve(:create_govern_policy, policy_store_project.project_namespace, owner)).to be(false)
      end

      context 'when the policy store experiment is inactive' do
        before do
          stub_application_setting(policy_store_experiment_enabled: false)
        end

        it 'is false for a group owner' do
          expect(resolve(:create_govern_policy, policy_store_group, owner)).to be(false)
        end
      end
    end

    describe 'on a personal namespace' do
      it 'is false for every field', :aggregate_failures do
        all_fields.each do |field|
          expect(resolve(field, personal_namespace, owner)).to be(false), "expected #{field} to be false"
        end
      end
    end

    context 'when security_orchestration_policies is not licensed' do
      before do
        stub_licensed_features(security_orchestration_policies: false)
      end

      where(:container, :user) do
        ref(:group)                       | ref(:owner)
        ref(:group_with_policy_project)   | ref(:owner)
        ref(:project)                     | ref(:owner)
        ref(:project_with_policy_project) | ref(:owner)
      end

      with_them do
        it 'is false for every security policy field', :aggregate_failures do
          security_policy_fields.each do |field|
            expect(resolve(field, namespace_for(container), user)).to be(false), "expected #{field} to be false"
          end
        end
      end
    end
  end
end
