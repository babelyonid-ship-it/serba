# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Namespace.userPermissions security policy abilities', feature_category: :security_policy_management do
  include GraphqlHelpers
  include Security::PolicyCspHelpers
  using RSpec::Parameterized::TableSyntax

  let_it_be(:owner) { create(:user) }
  let_it_be(:maintainer) { create(:user) }

  let_it_be(:pushable_policy_project) { create(:project, :private, maintainers: owner) }
  let_it_be(:unpushable_policy_project) { create(:project, :private) }

  let_it_be(:group) { create(:group, :private, owners: owner, maintainers: maintainer) }
  let_it_be(:group_with_policy_project) { create(:group, :private, owners: owner, maintainers: maintainer) }
  let_it_be(:group_with_unpushable_policy_project) do
    create(:group, :private, owners: owner, maintainers: maintainer)
  end

  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:project_with_policy_project) { create(:project, :private, group: group) }
  let_it_be(:project_with_unpushable_policy_project) { create(:project, :private, group: group) }

  let(:fields) do
    %w[createGovernPolicy createSecurityPolicy modifySecurityPolicy updateSecurityOrchestrationPolicyProject]
  end

  let(:query) do
    <<~QUERY
      query {
        namespace(fullPath: "#{container.full_path}") {
          userPermissions {
            #{fields.join("\n")}
          }
        }
      }
    QUERY
  end

  let(:permissions) { graphql_data_at(:namespace, :user_permissions) }

  # The HAML views read these helpers today; the fields must give the same answers.
  let(:helper) do
    Class.new do
      include Gitlab::Allowable
      include EE::SecurityOrchestrationHelper

      attr_reader :current_user

      def initialize(current_user)
        @current_user = current_user
      end
    end.new(current_user)
  end

  # A fresh record, so the memoized `designated_as_csp?` reflects the stubbed CSP setting.
  let(:helper_container) { container.class.find(container.id) }

  before_all do
    create(:security_orchestration_policy_configuration, :namespace,
      namespace: group_with_policy_project, security_policy_management_project: pushable_policy_project)
    create(:security_orchestration_policy_configuration, :namespace,
      namespace: group_with_unpushable_policy_project, security_policy_management_project: unpushable_policy_project)
    create(:security_orchestration_policy_configuration,
      project: project_with_policy_project, security_policy_management_project: pushable_policy_project)
    create(:security_orchestration_policy_configuration,
      project: project_with_unpushable_policy_project,
      security_policy_management_project: unpushable_policy_project)
  end

  before do
    stub_licensed_features(security_orchestration_policies: true)
  end

  shared_examples 'matches the security orchestration helpers' do
    it 'returns the four fields', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(graphql_errors).to be_nil
      expect(permissions.keys).to match_array(fields)
    end

    it 'combines createSecurityPolicy and modifySecurityPolicy into can_create_or_modify_security_policy?',
      :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(permissions['createSecurityPolicy'] || permissions['modifySecurityPolicy'])
        .to be(helper.can_create_or_modify_security_policy?(helper_container))
      expect(permissions['createSecurityPolicy'] && permissions['modifySecurityPolicy']).to be(false)
    end

    it 'returns can_update_security_orchestration_policy_project? as updateSecurityOrchestrationPolicyProject' do
      post_graphql(query, current_user: current_user)

      expect(permissions['updateSecurityOrchestrationPolicyProject'])
        .to be(helper.can_update_security_orchestration_policy_project?(helper_container))
    end

    it 'returns the create_govern_policy ability as createGovernPolicy' do
      post_graphql(query, current_user: current_user)

      expect(permissions['createGovernPolicy'])
        .to be(Ability.allowed?(current_user, :create_govern_policy, helper_container))
    end
  end

  where(:container, :current_user) do
    ref(:group)                                  | ref(:owner)
    ref(:group)                                  | ref(:maintainer)
    ref(:group_with_policy_project)              | ref(:owner)
    ref(:group_with_policy_project)              | ref(:maintainer)
    ref(:group_with_unpushable_policy_project)   | ref(:owner)
    ref(:project)                                | ref(:owner)
    ref(:project)                                | ref(:maintainer)
    ref(:project_with_policy_project)            | ref(:owner)
    ref(:project_with_policy_project)            | ref(:maintainer)
    ref(:project_with_unpushable_policy_project) | ref(:owner)
  end

  with_them do
    it_behaves_like 'matches the security orchestration helpers'
  end

  context 'when the group is designated as the CSP group' do
    let_it_be(:csp_group) { create(:group, :private, owners: owner) }
    let_it_be(:other_group) { create(:group, :private, owners: owner) }

    let(:current_user) { owner }

    before do
      stub_csp_group(csp_group)
    end

    context 'for the CSP group' do
      let(:container) { csp_group }

      it_behaves_like 'matches the security orchestration helpers'

      it 'returns updateSecurityOrchestrationPolicyProject as false' do
        post_graphql(query, current_user: current_user)

        expect(permissions['updateSecurityOrchestrationPolicyProject']).to be(false)
      end
    end

    context 'for a group that is not the CSP group' do
      let(:container) { other_group }

      it_behaves_like 'matches the security orchestration helpers'

      it 'returns updateSecurityOrchestrationPolicyProject as true' do
        post_graphql(query, current_user: current_user)

        expect(permissions['updateSecurityOrchestrationPolicyProject']).to be(true)
      end
    end
  end

  context 'when the policy store experiment is active for the group' do
    include_context 'with the policy store experiment active'

    let_it_be(:policy_store_group) { create(:group, :private, owners: owner, maintainers: maintainer) }

    let(:container) { policy_store_group }

    before_all do
      opt_root_group_into_policy_store!(policy_store_group)
    end

    where(:current_user, :expected) do
      ref(:owner)      | true
      ref(:maintainer) | false
    end

    with_them do
      it_behaves_like 'matches the security orchestration helpers'

      it 'returns createGovernPolicy' do
        post_graphql(query, current_user: current_user)

        expect(permissions['createGovernPolicy']).to be(expected)
      end
    end
  end

  context 'when the user cannot read the namespace' do
    let_it_be(:non_member) { create(:user) }

    let(:container) { group }

    it 'returns no namespace' do
      post_graphql(query, current_user: non_member)

      expect(graphql_data_at(:namespace)).to be_nil
    end
  end
end
